package com.aiskincare.mobile;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.view.View;
import org.json.JSONArray;
import org.json.JSONObject;
import java.time.LocalDate;
import java.time.format.DateTimeParseException;
import java.util.NavigableMap;
import java.util.TreeMap;

/** Uses the server's date interval for the x-axis. Missing days leave gaps in the curve. */
final class SkinTrackingChart extends View {
    private final NavigableMap<Long, Integer> values = new TreeMap<>();
    private final Paint pen = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final boolean compact;
    private final long first, last;


    SkinTrackingChart(Context context, JSONObject data, boolean compact, String metric) {
        super(context);
        this.compact = compact;

        first = day(data.optString("from"));
        last = day(data.optString("to"));
        JSONArray points = data.optJSONArray("points");
        StringBuilder summary = new StringBuilder(metric).append(" 점수");
        for (int i = 0; points != null && i < points.length(); i++) {
            JSONObject point = points.optJSONObject(i);
            if (point == null) continue;
            long date = day(point.optString("date"));
            int value = point.optInt("value", -1);
            if (date < first || date > last || date == Long.MIN_VALUE || value < 0 || value > 100) continue;
            values.put(date, value);
            summary.append(", ").append(shortDate(date)).append(" ").append(value).append("점");
        }
        setContentDescription(summary.toString());
    }

    private static long day(String text) {
        try { return LocalDate.parse(text).toEpochDay(); }
        catch (DateTimeParseException invalid) { return Long.MIN_VALUE; }
    }
    private static String shortDate(long day) {
        LocalDate date = LocalDate.ofEpochDay(day);
        return date.getMonthValue() + "/" + date.getDayOfMonth();
    }
    boolean hasPoints() { return !values.isEmpty(); }
    @Override protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        if (!hasPoints() || first == Long.MIN_VALUE || last < first) return;
        float density = getResources().getDisplayMetrics().density;
        canvas.save();
        canvas.scale(density, density);
        float width = getWidth() / density, height = getHeight() / density;
        float left = compact ? 5 : 28, right = width - 8, top = 12, bottom = height - (compact ? 8 : 24);
        pen.setTextSize(11);
        for (int value = 0; value <= 100; value += 50) {
            float y = bottom - value * (bottom - top) / 100f;
            pen.setColor(AppStyle.LINE); pen.setStrokeWidth(1);
            canvas.drawLine(left, y, right, y, pen);
            if (!compact) {
                pen.setColor(AppStyle.MUTED);
                canvas.drawText(Integer.toString(value), 0, y + 3, pen);
            }
        }
        long previous = Long.MIN_VALUE;
        float previousX = 0, previousY = 0;
        for (var entry : values.entrySet()) {
            float x = left + (entry.getKey() - first) * (right - left) / Math.max(1L, last - first);
            float y = bottom - entry.getValue() * (bottom - top) / 100f;
            pen.setColor(AppStyle.INK); pen.setStrokeWidth(2);
            if (previous == entry.getKey() - 1) canvas.drawLine(previousX, previousY, x, y, pen);
            canvas.drawCircle(x, y, 3.5f, pen);
            previous = entry.getKey(); previousX = x; previousY = y;
        }
        if (!compact) {
            pen.setColor(AppStyle.MUTED);
            canvas.drawText(shortDate(first), left, height - 4, pen);
            String end = shortDate(last);
            canvas.drawText(end, right - pen.measureText(end), height - 4, pen);
        }
        canvas.restore();
    }
}
