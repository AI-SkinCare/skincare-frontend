package com.aiskincare.mobile;

import android.net.Uri;
import org.json.JSONObject;
import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpCookie;
import java.net.HttpURLConnection;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/** Called from one worker thread. Only the refresh credential can survive process death. */
final class SpringClient {
    private final String base;
    private final RefreshStore store;
    private String access = "", refresh = "";
    SpringClient(String base) { this(base, null); }
    SpringClient(String base, RefreshStore store) { this.base = base; this.store = store; }

    JSONObject restore() throws Exception {
        refresh = store.read();
        if (refresh.isEmpty()) return null;
        try {
            return json("POST", "/auth/refresh", false, new JSONObject().put("refreshToken", refresh)).getJSONObject("user");
        } catch (Failure error) {
            if (error.status != 401) throw error;
            forget();
            return null;
        }
    }

    static class Failure extends IOException {
        final int status;
        final String code;
        Failure(int status, String message) { this(status, "", message); }
        Failure(int status, String code, String message) { super(message); this.status = status; this.code = code; }
    }

    interface Body { void write(OutputStream out) throws Exception; }

    private JSONObject request(String method, String path, boolean authenticated,
                               String contentType, Body body) throws Exception {
        try {
            return exchange(method, path, authenticated, contentType, body);
        } catch (Failure error) {
            if (error.status != 401 || !authenticated || refresh.isEmpty()) throw error;
            try {
                json("POST", "/auth/refresh", false, new JSONObject().put("refreshToken", refresh));
            } catch (Failure rejected) {
                if (rejected.status == 401) forget();
                throw rejected;
            }
            return exchange(method, path, true, contentType, body);
        }
    }

    private JSONObject exchange(String method, String path, boolean authenticated,
                                String type, Body body) throws Exception {
        if (base.isEmpty()) throw new IOException("Spring 서버 주소가 설정되지 않았어요.");
        HttpURLConnection connection = (HttpURLConnection) new URL(base + path).openConnection();
        try {
            connection.setRequestMethod(method);
            connection.setConnectTimeout(15000);
            connection.setReadTimeout(45000);
            connection.setInstanceFollowRedirects(false);
            connection.setUseCaches(false);
            connection.setRequestProperty("Accept", "application/json");
            connection.setRequestProperty("X-Client", "android");
            if (authenticated) connection.setRequestProperty("Authorization", "Bearer " + access);
            if (body != null) {
                connection.setDoOutput(true);
                connection.setRequestProperty("Content-Type", type);
                try (OutputStream out = connection.getOutputStream()) { body.write(out); }
            }
            int status = connection.getResponseCode();
            if (status == 204) return new JSONObject();
            if (status < 200 || status >= 300) {
                String message = "서버 요청을 완료하지 못했어요. (" + status + ")";
                String code = "";
                try (InputStream in = connection.getErrorStream()) {
                    JSONObject error = new JSONObject(read(in)).optJSONObject("error");
                    if (error != null) { message = error.optString("message", message); code = error.optString("code"); }
                } catch (Exception ignored) { /* An upstream proxy may send HTML. */ }
                throw new Failure(status, code, message);
            }
            try (InputStream in = connection.getInputStream()) {
                JSONObject data = new JSONObject(read(in)).getJSONObject("data");
                if (path.equals("/auth/login") || path.equals("/auth/refresh")) {
                    remember(data, connection);
                }
                return data;
            }
        } finally { connection.disconnect(); }
    }

    private static String read(InputStream in) throws IOException {
        ByteArrayOutputStream bytes = new ByteArrayOutputStream();
        byte[] buf = new byte[8192];
        int count;
        while ((count = in.read(buf)) != -1) bytes.write(buf, 0, count);
        return bytes.toString("UTF-8");
    }

    private JSONObject json(String method, String path, boolean authenticated, JSONObject body) throws Exception {
        return request(method, path, authenticated, "application/json",
                body == null ? null : out -> out.write(body.toString().getBytes(StandardCharsets.UTF_8)));
    }
    private void remember(JSONObject tokens, HttpURLConnection connection) throws Exception {
        String nextAccess = tokens.getString("accessToken");
        String nextRefresh = tokens.isNull("refreshToken") ? "" : tokens.optString("refreshToken");
        if (nextRefresh.isEmpty()) nextRefresh = refreshCookie(connection);
        if (nextRefresh.isEmpty()) throw new IOException("로그인 세션 갱신 정보를 받지 못했어요.");
        if (store != null) store.write(nextRefresh);
        access = nextAccess;
        refresh = nextRefresh;
    }

    private static String refreshCookie(HttpURLConnection connection) {
        boolean https = "https".equalsIgnoreCase(connection.getURL().getProtocol());
        for (Map.Entry<String, List<String>> header : connection.getHeaderFields().entrySet()) {
            if (!"Set-Cookie".equalsIgnoreCase(header.getKey())) continue;
            for (String value : header.getValue()) {
                try {
                    for (HttpCookie cookie : HttpCookie.parse(value)) {
                        if ("refresh_token".equals(cookie.getName()) && !cookie.hasExpired()
                                && (!cookie.getSecure() || https)) return cookie.getValue();
                    }
                } catch (IllegalArgumentException ignored) {
                    // An unrelated or malformed cookie should not prevent login.
                }
            }
        }
        return "";
    }

    void forget() { access = ""; refresh = ""; if (store != null) store.clear(); }
    JSONObject me() throws Exception { return json("GET", "/users/me", true, null); }
    JSONObject searchKnowledge(String query, String kind) throws Exception {
        return json("POST", "/knowledge/search", true, new JSONObject().put("query", query).put("kind", kind));
    }
    void deleteAccount() throws Exception { json("DELETE", "/users/me", true, null); forget(); }
    JSONObject login(String email, String password) throws Exception {
        return json("POST", "/auth/login", false, new JSONObject().put("email", email).put("password", password));
    }
    void signup(String email, String password, String nickname, JSONObject agreements) throws Exception {
        json("POST", "/auth/signup", false, new JSONObject().put("email", email).put("password", password)
                .put("nickname", nickname).put("agreements", agreements));
    }
    void logout() throws Exception {
        // Refresh may rotate the token before a second attempt.
        try { request("POST", "/auth/logout", true, "application/json", out ->
                out.write(new JSONObject().put("refreshToken", refresh).toString().getBytes(StandardCharsets.UTF_8))); }
        finally { forget(); }
    }
    JSONObject systemStatus() throws Exception { return json("GET", "/system/status", false, null); }

    void requireSideModel() throws Exception {
        JSONObject status = systemStatus();
        if (!status.optBoolean("aiAvailable") || !status.optBoolean("sideCaptureAvailable")) {
            throw new Failure(503, "팀 서버의 측면 DINOv2가 아직 준비되지 않았어요. 정면으로 다시 촬영하거나 나중에 시도해 주세요.");
        }
    }
    JSONObject submit(Photo photo, JSONObject survey) throws Exception {
        if ("side".equals(survey.optString("captureView"))) requireSideModel();
        String boundary = "skin-" + UUID.randomUUID();
        return request("POST", "/analyses", true, "multipart/form-data; boundary=" + boundary, out -> {
            write(out, "--" + boundary + "\r\nContent-Disposition: form-data; name=\"image\"; filename=\""
                    + photo.format.filename + "\"\r\nContent-Type: " + photo.format.mimeType + "\r\n\r\n");
            out.write(photo.data);
            write(out, "\r\n--" + boundary + "\r\nContent-Disposition: form-data; name=\"survey\"\r\nContent-Type: text/plain; charset=utf-8\r\n\r\n");
            write(out, survey.toString() + "\r\n--" + boundary + "--\r\n");
        });
    }
    private static void write(OutputStream out, String text) throws IOException {
        out.write(text.getBytes(StandardCharsets.UTF_8));
    }
    JSONObject tracking(String period, String metric) throws Exception {
        return json("GET", "/tracking?period=" + Uri.encode(period) + "&metric=" + Uri.encode(metric) + "&tz=Asia%2FSeoul", true, null);
    }
    JSONObject candidateIngredients() throws Exception {
        return json("GET", "/ingredient-candidates?tz=Asia%2FSeoul", true, null);
    }
    JSONObject insights(String period) throws Exception {
        return json("GET", "/insights?period=" + Uri.encode(period) + "&tz=Asia%2FSeoul", true, null);
    }
    JSONObject history(int page) throws Exception { return json("GET", "/analyses?page=" + page + "&size=20", true, null); }
    JSONObject detail(String id) throws Exception { return json("GET", "/analyses/" + Uri.encode(id), true, null); }
    void deleteAnalysis(String id) throws Exception { json("DELETE", "/analyses/" + Uri.encode(id), true, null); }
    JSONObject retry(String id) throws Exception {
        return json("POST", "/analyses/" + Uri.encode(id) + "/recommendation/retry", true, null);
    }
}
