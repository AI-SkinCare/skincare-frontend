package com.aiskincare.mobile;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.net.Uri;
import android.os.SystemClock;
import android.test.ActivityInstrumentationTestCase2;
import android.view.View;
import android.view.ViewGroup;
import android.widget.*;
import org.json.JSONObject;
import java.io.File;
import java.io.FileOutputStream;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicReference;

@SuppressWarnings("deprecation")
public final class MobileFlowTest extends ActivityInstrumentationTestCase2<MainActivity> {
    public MobileFlowTest() { super(MainActivity.class); }

    public void testHomeHidesKnowledgeSearch() throws Exception {
        MainActivity app = getActivity();
        JSONObject user = new JSONObject().put("id", 23001).put("nickname", "테스트");
        onUi(() -> app.signedIn("home@example.invalid", user));
        await("오늘의 피부", 5000);
        onUi(() -> {
            for (Button button : views(Button.class)) {
                assertFalse(button.getText().toString().equals("피부 자료 검색"));
            }
        });
    }
    public void testNewSurveyUsesPreviousBasicsAndClearsReportedSymptoms() throws Exception {
        MainActivity app=getActivity();
        var prior=new JSONObject().put("gender","female").put("ageBand","30s").put("skinType","dry")
                .put("captureView","side").put("sleepHours",7).put("concerns",new org.json.JSONArray().put("dryness"))
                .put("avoidIngredients",new org.json.JSONArray().put("향료"))
                .put("symptomProfile",new JSONObject().put("itch","occasional"));
        var defaults=MainActivity.class.getDeclaredMethod("applyDefaults",JSONObject.class);
        var open=MainActivity.class.getDeclaredMethod("survey");
        defaults.setAccessible(true); open.setAccessible(true);
        onUi(()->{
            try { defaults.invoke(app,prior); open.invoke(app); }
            catch (ReflectiveOperationException error) { throw new AssertionError(error); }
            assertTrue(button("여성").isSelected()); assertTrue(button("건성").isSelected());
            click("다음");
            assertTrue(button("건조·각질").isSelected()); assertFalse(button("가끔").isSelected());
            assertTrue(button("분석 시작").isEnabled());
        });
        assertTrue(hasText("7")); assertTrue(hasText("향료"));
    }

    public void testSurveyValidationAndQuickRequestsKeepTheDraft() throws Exception {
        MainActivity app = getActivity();
        var initial = new JSONObject().put("currentProducts", new org.json.JSONArray().put("기존 제품"))
                .put("sleepHours", 7).put("concerns", new org.json.JSONArray().put("dryness"));
        var defaults = MainActivity.class.getDeclaredMethod("applyDefaults", JSONObject.class);
        var open = MainActivity.class.getDeclaredMethod("optionalSurvey");
        defaults.setAccessible(true);
        open.setAccessible(true);
        onUi(() -> {
            try {
                defaults.invoke(app, initial);
                open.invoke(app);
            } catch (ReflectiveOperationException error) { throw new AssertionError(error); }
            List<EditText> fields = views(EditText.class);
            EditText hours = fields.get(0), products = fields.get(1), note = fields.get(3);
            hours.setText("15");
            assertFalse(button("분석 시작").isEnabled());
            click("수면 시간은 0~14시간으로 입력해 주세요  ›");
            hours.setText("0");
            assertTrue(button("분석 시작").isEnabled());
            hours.setText("14");
            products.setText("，、");
            assertFalse(button("분석 시작").isEnabled());
            products.setText("1,2,3,4,5,6");
            assertFalse(button("분석 시작").isEnabled());
            products.setText("크림");
            fields.get(2).setText(new String(new char[101]).replace('\0', '가'));
            assertFalse(button("분석 시작").isEnabled());
            fields.get(2).setText("향료");
            assertTrue(button("분석 시작").isEnabled());
            note.setText("글리세린은 빼 주세요.");
            click("보습제만");
            click("선크림만");
            assertEquals("글리세린은 빼 주세요.\n선크림만 추천해 주세요.", note.getText().toString());
            click("선크림만");
            assertEquals("글리세린은 빼 주세요.", note.getText().toString());
            click("두 제품 모두");
            tab("피부 고민 · 잘 모르겠어요");
            assertSame(note, views(EditText.class).get(3));
            assertFalse(button("건조·각질").isSelected());
            assertTrue(button("분석 시작").isEnabled());
            char[] longNote = new char[301];
            java.util.Arrays.fill(longNote, '가');
            note.setText(new String(longNote));
            assertFalse(button("분석 시작").isEnabled());
            note.setText(new String(longNote, 0, 300));
            assertTrue(button("분석 시작").isEnabled());
        });
    }

    public void testUncertainPhotoShowsSurveyCareWithoutDiseaseAdvice() throws Exception {
        var app = getActivity();
        var scope = new org.json.JSONArray().put("사진 분류가 불확실해 설문만 반영했어요.");
        var reply = new JSONObject().put("status", "COMPLETED").put("recommendationStatus", "generated")
                .put("guidance", scope)
                .put("disease", new JSONObject().put("label", "아토피").put("uncertain", true).put("confidence", .55))
                .put("generation", new JSONObject().put("origin", "source_cards"))
                .put("recommendation", new JSONObject().put("inputNotes", scope).put("ingredients", new org.json.JSONArray()
                        .put(new JSONObject().put("name", "글리세린"))));
        onUi(() -> app.openReport(reply));
        await("분류 불확실", 3000);
        await("설문 기반 기본 관리", 3000);
        onUi(() -> click("추천 자세히 보기"));
        await("글리세린", 3000);
        await("사진 분류가 불확실해 설문만 반영했어요.", 3000);
        assertFalse(hasText("일상 관리"));
        assertFalse(hasText("식습관 메모"));
    }

    public void testFramingGateChecksBothSidesAndDistance() {
        android.graphics.RectF guide=new android.graphics.RectF(0,0,300,400);
        android.graphics.RectF face=new android.graphics.RectF(60,80,240,320);
        assertTrue(FaceFrame.aligned(face,guide,45,0,true));
        assertTrue(FaceFrame.aligned(face,guide,-45,0,true));
        assertFalse(FaceFrame.aligned(face,guide,0,0,true));
        assertFalse(FaceFrame.aligned(face,guide,45,0,false));
        face.offset(90,0);
        assertFalse(FaceFrame.aligned(face,guide,45,0,true));
    }
    public void testSharedSideResultShowsUntimedCare() throws Exception {
        JSONObject item;
        try (var stream = getInstrumentation().getContext().getAssets().open("parity-side-result.json");
             var reader = new java.util.Scanner(stream, "UTF-8").useDelimiter("\\A")) {
            item = new JSONObject(reader.next());
        }
        MainActivity app = getActivity();
        onUi(() -> app.openReport(item));
        await("측면 사진 · 시험 기능", 3000);
        await("79.3점 / 100점", 3000);
        await("왜 이렇게 분류했나요?", 3000);
        await("측면 사진 · DINOv2", 3000);
        await("‘정상’ 79.3점, 다음 후보 ‘아토피’ 12.0점으로 67.3점 차이가 났어요.", 3000);
        await("이 결과에는 표시할 수 있는 참고 영역 지도가 없어요.", 3000);
        onUi(() -> click("추천 자세히 보기"));
        await("글리세린", 3000);
        await("세라마이드", 3000);
        onUi(() -> click("글리세린 근거 보기  ＋"));
        await("이번 추천에 연결된 근거", 3000);
        await("근거의 한계", 3000);
        await("Breternitz et al. 2008, glycerol-based emollient in atopic dermatitis", 3000);
        onUi(() -> click("세라마이드 근거 보기  ＋"));
        await("이 결과에는 성분별 출처가 저장되어 있지 않아요.", 3000);
        await("일반 참고자료", 3000);
        await("Spada et al. 2021, ceramide-dominant cream and cleanser regimen", 3000);
        await("이 분류에는 별도의 식습관 자료가 없어 일반 식생활 지침을 표시해요.", 3000);
        await("시간대 무관", 3000);
        await("자극이 생기면 사용을 중단한다.", 3000);
        assertFalse(hasText("아침"));
        assertFalse(hasText("주간 관리"));
    }
    public void testProductInstructionsRepeatOnlyAcrossTimeGroups() throws Exception {
        JSONObject item;
        try (var stream = getInstrumentation().getContext().getAssets().open("parity-side-result.json");
             var reader = new java.util.Scanner(stream, "UTF-8").useDelimiter("\\A")) {
            item = new JSONObject(reader.next());
        }
        var routine = new org.json.JSONArray();
        String shared = "제품 표시대로 사용한다.";
        String caution = "자극이 생기면 사용을 중단한다.";
        String[] actions = {shared, caution, shared, caution, shared};
        for (int i = 0; i < actions.length; i++) {
            routine.put(new JSONObject().put("step", i + 1).put("time", i == 4 ? "weekly" : "anytime")
                    .put("action", actions[i]));
        }
        item.getJSONObject("recommendation").put("routine", routine);
        MainActivity app = getActivity();
        onUi(() -> app.openReport(item));
        await("추천 자세히 보기", 3000);
        onUi(() -> click("추천 자세히 보기"));
        await("주간 관리", 3000);
        await("시간대 무관", 3000);
        assertEquals(java.util.Arrays.asList(shared, caution), routineActions("시간대 무관"));
        assertEquals(java.util.Collections.singletonList(shared), routineActions("주간 관리"));
    }
    private List<String> routineActions(String title) {
        List<String> actions = new ArrayList<>();
        onUi(() -> {
            for (TextView label : views(TextView.class)) {
                if (!title.contentEquals(label.getText())) continue;
                ViewGroup group = (ViewGroup) label.getParent();
                for (int i = 0; i < group.getChildCount(); i++) {
                    View child = group.getChildAt(i);
                    if (child != label && child instanceof TextView) {
                        actions.add(((TextView) child).getText().toString());
                    }
                }
            }
        });
        return actions;
    }
    public void testClassificationScoresHandleRoundedTieAndMissingData() throws Exception {
        JSONObject probabilities = new JSONObject().put("정상", .5002).put("아토피", .4998).put("건선", 1.4);
        JSONObject disease = new JSONObject().put("label", "정상").put("confidence", .5002)
                .put("probabilities", probabilities);
        var candidates = ClassificationDisplay.candidates(disease);
        assertEquals(2, candidates.size());
        assertEquals("‘정상’ 50.0점, 다음 후보 ‘아토피’ 50.0점으로 표시 점수가 같아요.",
                ClassificationDisplay.reason(disease, candidates));
        assertNull(ClassificationDisplay.points(1.2));
        assertNull(ClassificationDisplay.points(Double.NaN));
        disease.put("label", "아토피").put("confidence", .4998);
        assertEquals("이 결과에서는 분류 후보별 점수를 비교할 수 없어요.", ClassificationDisplay.reason(disease, candidates));
    }
    public void testSideFaceAcceptsEitherDirectionAndRejectsFrontal() throws Exception {
        try (var side = getInstrumentation().getContext().getAssets().open("fictional-side-face.jpg")) {
            Bitmap bitmap = android.graphics.BitmapFactory.decodeStream(side);
            for (int direction : new int[]{1, -1}) {
                android.graphics.Matrix transform = new android.graphics.Matrix();
                transform.setScale(direction, 1);
                Bitmap image = Bitmap.createBitmap(bitmap, 0, 0, bitmap.getWidth(), bitmap.getHeight(), transform, true);
                var encoded = new java.io.ByteArrayOutputStream();
                image.compress(Bitmap.CompressFormat.JPEG, 90, encoded);
                Photo.decode(android.graphics.ImageDecoder.createSource(java.nio.ByteBuffer.wrap(encoded.toByteArray()))).requireSideFace();
            }
        }
        try (var front = getInstrumentation().getContext().getAssets().open("fictional-frontal-face.jpg")) {
            var data = new java.io.ByteArrayOutputStream();
            byte[] buffer = new byte[8192];
            int count;
            while ((count = front.read(buffer)) != -1) data.write(buffer, 0, count);
            Photo face = Photo.decode(android.graphics.ImageDecoder.createSource(java.nio.ByteBuffer.wrap(data.toByteArray())));
            face.requireOneFace();
            try { face.requireSideFace(); fail("Frontal photo accepted as side"); }
            catch (IllegalArgumentException expected) { assertTrue(expected.getMessage().contains("정면")); }
        }
    }

    public void testCatalogRequiresIngredientAndKnownExclusions() throws Exception {
        assertTrue(CareGuide.hasUnverifiedRestrictions("글리세린은 빼 주세요.\n선크림만 추천해 주세요."));
        assertTrue(CareGuide.hasUnverifiedRestrictions("글리세린 알레르기가 있어요."));
        assertFalse(CareGuide.hasUnverifiedRestrictions("보습제와 선크림을 추천해 주세요."));
        var catalog = new CareGuide(getInstrumentation().getTargetContext());
        var names = new org.json.JSONArray().put(new JSONObject().put("name", "Zinc Oxide"));
        assertEquals(1, catalog.products(names, new org.json.JSONArray()).size());
        assertEquals(1, catalog.products(names, new org.json.JSONArray().put("향료")).size());
        assertTrue(catalog.products(names, null).isEmpty());
        assertTrue(catalog.products(names, new org.json.JSONArray().put("GLYCERIN")).isEmpty());
        assertTrue(catalog.products(names, new org.json.JSONArray().put("알 수 없는 성분")).isEmpty());
        assertTrue(catalog.products(new org.json.JSONArray(), new org.json.JSONArray()).isEmpty());
    }

    public void testDailyDiaryEditsGapAndAccountIsolation() throws Exception {
        var context = getInstrumentation().getTargetContext();
        var settings = context.getSharedPreferences("MainActivity", 0);
        String previousServer = settings.getString("spring", null);
        settings.edit().putString("spring", "http://10.0.2.2:1/api/v1").commit();
        var app = getActivity();
        var owner = new JSONObject().put("id", 87234101);
        var other = new JSONObject().put("id", 87234102);
        String earlier = java.time.LocalDate.now().minusDays(3).toString();
        try {
            onUi(() -> {
                app.signedIn("diary@example.invalid", owner);
                app.journal().edit().clear().putString(earlier, "{\"score\":4,\"product\":\"\"}").commit();
                tab("내 정보"); click("매일 피부 기록");
                views(Spinner.class).get(0).setSelection(8);
                views(EditText.class).get(0).setText("샘플 보습제");
                click("오늘 기록 저장");
            });
            await(earlier + " 대비 3점 상승", 4000);
            await("7점 − 4점 = 3점", 4000);
            await("사용 제품 · 샘플 보습제", 4000);
            onUi(() -> { views(Spinner.class).get(0).setSelection(4); click("오늘 기록 수정"); });
            await(earlier + " 대비 1점 하락", 4000);
            await("3점 − 4점 = -1점", 4000);
            assertEquals(2, app.journal().getAll().size());
            onUi(() -> { app.signedIn("other@example.invalid", other); tab("내 정보"); click("매일 피부 기록"); });
            await("첫 기록부터 날짜별로 쌓여요.", 4000);
            onUi(() -> { app.signedIn("diary@example.invalid", owner); tab("내 정보"); click("매일 피부 기록"); });
            await(earlier + " 대비 1점 하락", 4000);
        } finally {
            onUi(() -> { app.signedIn("diary@example.invalid", owner); app.journal().edit().clear().commit(); });
            settings.edit().putString("spring", previousServer).commit();
        }
    }

    public void testResultShowsCareDietAndMatchedProductOnlyAfterGeneration() throws Exception {
        var input = new JSONObject().put("status", "COMPLETED").put("recommendationStatus", "generated")
                .put("disease", new JSONObject().put("label", "여드름").put("uncertain", false))
                .put("survey", new JSONObject().put("avoidIngredients", new org.json.JSONArray()))
                .put("recommendation", new JSONObject().put("ingredients", new org.json.JSONArray()
                        .put(new JSONObject().put("name", "징크옥사이드"))));
        var app = getActivity();
        onUi(() -> { app.openReport(input); click("추천 자세히 보기"); });
        await("일상 관리", 2000);
        await("식습관 메모", 2000);
        await("일치한 추천 성분 · 징크옥사이드", 2000);
        await("제조사 표기 · zinc oxide", 2000);
        await("사진의 ‘여드름’ 분류에 연결한 자료예요. 설문에는 식사 기록이 없어요.", 2000);
        await("제조사 성분표", 2000);
        input.put("generation", new JSONObject().put("origin", "not_generated"));
        onUi(() -> app.openReport(input));
        assertFalse(hasText("추천 자세히 보기"));
        assertFalse(hasText("제조사 성분표"));
    }
    public void testAlternateBackendRequiresHttpsAndApiPath() {
        assertTrue(MainActivity.validServer("https://backend.example.org:9443/api/v1"));
        assertFalse(MainActivity.validServer("http://backend.example.org/api/v1"));
        assertFalse(MainActivity.validServer("https://backend.example.org"));
        assertFalse(MainActivity.validServer("https://other@backend.example.org/api/v1"));
        assertFalse(MainActivity.validServer("https://backend.example.org/api/v1?token=x"));
    }

    public void testRearCameraReturnsFullSizeJpeg() throws Exception { checkCapture(true); }
    public void testFrontCameraReturnsFullSizeJpeg() throws Exception { checkCapture(false); }
    private void checkCapture(boolean rear) throws Exception {
        MainActivity activity=getActivity();
        AtomicReference<CaptureDialog> dialog=new AtomicReference<>();
        AtomicReference<byte[]> jpeg=new AtomicReference<>();
        AtomicReference<String> problem=new AtomicReference<>();
        onUi(()->{
            CaptureDialog d=new CaptureDialog(activity,rear,jpeg::set,problem::set);
            dialog.set(d); d.show();
        });
        try {
            long end=SystemClock.elapsedRealtime()+15000;
            while(SystemClock.elapsedRealtime()<end && jpeg.get()==null && problem.get()==null) {
                java.lang.reflect.Field field=CaptureDialog.class.getDeclaredField("camera");
                field.setAccessible(true);
                var camera=(android.hardware.Camera)field.get(dialog.get());
                if(camera!=null){
                    SystemClock.sleep(800);
                    onUi(()->{
                        List<Button> buttons=new ArrayList<>();
                        collect(dialog.get().getWindow().getDecorView(),Button.class,buttons);
                        for(Button b:buttons) if("사진 촬영".contentEquals(b.getContentDescription()))
                            assertFalse("No face in virtual camera scene",b.isEnabled());
                        // Verify sensor JPEG delivery independently of the no-face shutter interlock.
                        camera.takePicture(null,null,(bytes,source)->jpeg.set(bytes));
                    });
                    break;
                }
                SystemClock.sleep(200);
            }
            while(jpeg.get()==null && problem.get()==null && SystemClock.elapsedRealtime()<end) SystemClock.sleep(100);
            assertNull(problem.get());
            assertNotNull("No full-size capture from camera",jpeg.get());
            Photo photo=Photo.decode(android.graphics.ImageDecoder.createSource(java.nio.ByteBuffer.wrap(jpeg.get())));
            assertTrue(photo.data.length>0);
        } finally { onUi(()->dialog.get().dismiss()); }
    }

    public void testWithheldNeverRendersStaleIngredients() throws Exception {
        JSONObject report=new JSONObject().put("status","COMPLETED").put("recommendationStatus","generated")
                .put("recommendation",new JSONObject());
        assertTrue(MainActivity.showRecommendation(report));
        report.put("generation",new JSONObject().put("origin","not_generated"));
        assertFalse(MainActivity.showRecommendation(report));
        report.put("generation",new JSONObject().put("qualityStatus","withheld"));
        assertFalse(MainActivity.showRecommendation(report));
        report.put("generation",JSONObject.NULL).put("status","WITHHELD");
        assertFalse(MainActivity.showRecommendation(report));
    }

    // Run only against a disposable localhost Spring database with the real or fixture AI attached.
    public void testLocalSpringFlow() throws Exception { checkLocalSpringFlow(false); }

    public void testLocalKnowledgeSearch() throws Exception {
        assertEquals("http://10.0.2.2:3000/api/v1", BuildConfig.SPRING_URL);
        getActivity();
        String email = "knowledge-" + UUID.randomUUID() + "@example.invalid";
        String password = UUID.randomUUID() + "a1!";
        SpringClient account = new SpringClient(BuildConfig.SPRING_URL);
        account.signup(email, password, "자료검색", new JSONObject().put("terms",true).put("privacy",true)
                .put("imageProcessing",true).put("over14",true));
        try {
            onUi(() -> {
                List<EditText> fields = views(EditText.class);
                fields.get(0).setText(email); fields.get(1).setText(password); click("로그인");
            });
            await("오늘의 피부", 15000);
            onUi(() -> { tab("내 정보"); click("매일 피부 기록"); click("점수 계산 근거"); });
            await("답변 출처 · SkinCare · 앱 계산 방식", 20000);
            onUi(() -> { views(EditText.class).get(0).setText("나트륨 영양표시"); click("검색"); });
            await("답변 출처 · 식품의약품안전처 · 식품안전나라", 20000);
            onUi(() -> { views(Spinner.class).get(0).setSelection(1); views(EditText.class).get(0).setText("세라마이드"); });
            onUi(() -> click("검색"));
            await("미국 국립의학도서관 · PubMed", 15000);
            onUi(() -> { views(Spinner.class).get(0).setSelection(2); views(EditText.class).get(0).setText("징크옥사이드"); });
            onUi(() -> click("검색"));
            await("미국 제품 라벨 · openFDA", 15000);
            onUi(() -> { views(EditText.class).get(0).setText("기차시간표"); click("검색"); });
            await("선택한 자료에서 질문에 맞는 근거를 찾지 못했어요. 성분명이나 다른 검색어로 찾아보세요.", 12000);
            onUi(() -> getActivity().onBackPressed());
            await("날짜별 변화", 3000);
            JSONObject report = new JSONObject().put("status", "COMPLETED")
                    .put("recommendationStatus", "generated").put("recommendation", new JSONObject())
                    .put("disease", new JSONObject().put("label", "아토피").put("uncertain", false));
            onUi(() -> { getActivity().openReport(report); click("추천 자세히 보기"); click("이 관리법의 연구 근거"); });
            await("답변 출처 · 미국 국립의학도서관 · PubMed Central", 20000);
            assertPaperClick("Giam 외 · 아토피 피부염의 목욕 후 보습 (2016)", "PMC4850335", "care-paper");
        } finally { account.login(email, password); account.deleteAccount(); }
    }
    public void testCenteredSideCropKeepsSquareAndRoundsOddBordersDown() {
        assertEquals(new android.graphics.Rect(0, 0, 1080, 1080), FaceFrame.centeredSideCrop(1080, 1080));
        assertEquals(new android.graphics.Rect(200, 0, 1000, 800), FaceFrame.centeredSideCrop(1201, 800));
        assertEquals(new android.graphics.Rect(0, 200, 800, 1000), FaceFrame.centeredSideCrop(800, 1201));
    }

    public void testLocalSpringSideFlow() throws Exception { checkLocalSpringFlow(true); }
    private void checkLocalSpringFlow(boolean side) throws Exception {
        assertEquals("http://10.0.2.2:3000/api/v1", BuildConfig.SPRING_URL);
        var target = getInstrumentation().getTargetContext();
        String className = new android.content.ComponentName(target, MainActivity.class).getShortClassName();
        var preferences = target.getSharedPreferences(className.startsWith(".") ? className.substring(1) : className, 0);
        String previous = preferences.getString("spring", null);
        assertTrue(preferences.edit().putString("spring", BuildConfig.SPRING_URL).commit());
        try {
            exerciseLocalSpringFlow(side);
        } finally {
            assertTrue(preferences.edit().putString("spring", previous).commit());
        }
    }

    private void exerciseLocalSpringFlow(boolean side) throws Exception {
        MainActivity app=getActivity();
        String email="android-"+UUID.randomUUID()+"@example.invalid";
        String password=UUID.randomUUID()+"a1!";
        SpringClient account=new SpringClient(BuildConfig.SPRING_URL);
        account.signup(email,password,"연동시험",new JSONObject().put("terms",true).put("privacy",true)
                .put("imageProcessing",true).put("over14",true));
        File input=new File(app.getCacheDir(),"fictional-face-test.jpg");
        try {
            await("로그인",15000);
            onUi(()->{
                List<EditText> fields=views(EditText.class);
                fields.get(0).setText(email); fields.get(1).setText(password); click("로그인");
            });
            await("첫 분석 시작",20000);
            onUi(()->click("첫 분석 시작"));
            if (hasText("촬영 화면으로")) onUi(()->click("촬영 화면으로"));
            await("얼굴 사진을 준비해 주세요.",5000);
            if (side) captureScreen("capture-angle-choice");
            String requestedAngle = side ? "측면" : "정면";
            String otherAngle = side ? "정면" : "측면";
            onUi(() -> {
                assertFalse(button("정면").isSelected());
                assertFalse(button("측면").isSelected());
                assertFalse(button("촬영하기").isEnabled());
                assertFalse(button("앨범에서 선택").isEnabled());
                assertFalse(button("다음").isEnabled());
                click(requestedAngle);
                assertTrue(button(requestedAngle).isSelected());
                assertTrue(button("촬영하기").isEnabled());
                assertTrue(button("앨범에서 선택").isEnabled());
            });
            Bitmap sample=Bitmap.createBitmap(840,800,Bitmap.Config.ARGB_8888);
            sample.eraseColor(0xffb9cecd);
            java.io.ByteArrayOutputStream flat=new java.io.ByteArrayOutputStream();
            sample.compress(Bitmap.CompressFormat.PNG,100,flat);
            try {
                Photo.decode(android.graphics.ImageDecoder.createSource(java.nio.ByteBuffer.wrap(flat.toByteArray())));
                fail("A solid frame must be rejected before upload");
            } catch(IllegalArgumentException expected) { assertTrue(expected.getMessage().contains("단색")); }
            android.graphics.Paint paint=new android.graphics.Paint(); paint.setColor(0xff426a70);
            new Canvas(sample).drawRect(0,0,275,800,paint);
            flat.reset(); sample.compress(Bitmap.CompressFormat.PNG,100,flat);
            assertFaceRejected(flat.toByteArray());
            byte[] portrait;
            String assetName=side ? "fictional-side-face.jpg" : "fictional-frontal-face.jpg";
            try(java.io.InputStream asset=getInstrumentation().getContext().getAssets().open(assetName);
                java.io.ByteArrayOutputStream loaded=new java.io.ByteArrayOutputStream()) {
                byte[] chunk=new byte[8192]; int n;
                while((n=asset.read(chunk))!=-1) loaded.write(chunk,0,n);
                portrait=loaded.toByteArray();
            }
            Bitmap person=android.graphics.BitmapFactory.decodeByteArray(portrait,0,portrait.length);
            Bitmap pair=Bitmap.createBitmap(1600,800,Bitmap.Config.ARGB_8888);
            Canvas canvas=new Canvas(pair);
            canvas.drawBitmap(person,null,new android.graphics.Rect(0,0,800,800),null);
            canvas.drawBitmap(person,null,new android.graphics.Rect(800,0,1600,800),null);
            flat.reset(); pair.compress(Bitmap.CompressFormat.JPEG,90,flat);
            assertFaceRejected(flat.toByteArray());
            try(FileOutputStream f=new FileOutputStream(input)){ f.write(portrait); }
            onUi(()->app.onActivityResult(20,Activity.RESULT_OK,new Intent().setData(Uri.fromFile(input))));
            await("얼굴 위치 맞추기",12000);
            getInstrumentation().waitForIdleSync();
            onUi(()->click("이 사진 사용"));
            await("이 사진으로 분석할게요.",10000);
            onUi(() -> {
                click(otherAngle);
                assertFalse("Changing the angle must discard the previous photo", button("다음").isEnabled());
                click(requestedAngle);
                assertFalse("Switching back cannot restore the discarded photo", button("다음").isEnabled());
                app.onActivityResult(20, Activity.RESULT_OK, new Intent().setData(Uri.fromFile(input)));
            });
            await("얼굴 위치 맞추기", 12000);
            getInstrumentation().waitForIdleSync();
            onUi(() -> click("이 사진 사용"));
            await("이 사진으로 분석할게요.", 10000);
            captureScreen("capture");
            onUi(()->click("다음"));
            await("기본 정보를 알려 주세요.",3000);
            getInstrumentation().waitForIdleSync();
            onUi(()->{
                Button lastAge = button("70대");
                assertEquals("Empty grid cells must not stretch the age row",
                        lastAge.getHeight(), ((View) lastAge.getParent()).getHeight());
                assertFalse(button("다음").isEnabled());
                click("여성");
                click("30대");
                click("중성");
                assertTrue(button("다음").isEnabled());
            });
            captureScreen("survey");
            onUi(()->click("다음"));
            await("오늘의 기록",4000);
            onUi(()->{
                click("가끔");
                click("건조함");
                click("1~4주");
                click("볼");
                click("예");
                List<Button> noButtons = new ArrayList<>();
                for (Button b : views(Button.class)) if ("아니요".contentEquals(b.getText())) noButtons.add(b);
                noButtons.get(1).performClick();
                click("건조·각질");
                getActivity().onBackPressed();
                assertTrue(button("여성").isSelected());
                assertTrue(button("30대").isSelected());
                click("다음");
                assertTrue(button("가끔").isSelected());
                assertTrue(button("볼").isSelected());
                assertFalse(button("분석 시작").isEnabled());
                for (String field : new String[]{"수면 시간","물 섭취량","햇빛 노출","스트레스","사용 중인 제품"}) {
                    boolean found = false;
                    for (Button b : views(Button.class)) {
                        if ((field+" · 잘 모르겠어요").contentEquals(b.getContentDescription()==null?"":b.getContentDescription())) {
                            b.performClick(); found=true; break;
                        }
                    }
                    assertTrue(field,found);
                }
                click("분석 시작");
            });
            await("분석 결과",65000);
            long limit=SystemClock.elapsedRealtime()+180000;
            while(!hasText("완료") && !hasText("추천 보류") && SystemClock.elapsedRealtime()<limit) {
                assertFalse(hasText("처리 실패")); SystemClock.sleep(500);
            }
            assertTrue(hasText("완료") || hasText("추천 보류"));
            captureScreen("report");
            if (hasText("완료")) {
                onUi(()->click("추천 자세히 보기"));
                await("추천 성분",5000);
                if (hasText("저녁")) onUi(()->{ click("저녁"); assertTrue(button("저녁").isSelected()); });
                onUi(()->getActivity().onBackPressed());
                await("분석 결과",5000);
            }
            onUi(()->click("지난 분석 보기")); await("전체 기록",5000);
            account.login(email,password);
            java.lang.reflect.Field accessToken = SpringClient.class.getDeclaredField("access");
            accessToken.setAccessible(true);
            accessToken.set(account, "expired-for-refresh-test");
            JSONObject item=account.history(1).getJSONArray("items").getJSONObject(0);
            JSONObject detail=account.detail(item.getString("analysisId"));
            assertEquals(side ? "side":"front",detail.getJSONObject("survey").getString("captureView"));
            if (side) {
                assertEquals("dinov2_linear_875acf74c4",detail.getJSONObject("disease").getString("modelVersion"));
                assertEquals("generated",detail.getString("recommendationStatus"));
                assertEquals("source_linked", detail.getJSONObject("generation").getString("evidenceStatus"));
                assertLiveRecommendationPaper(detail);
            } else {
                assertTrue(detail.getJSONObject("disease").getString("modelVersion").startsWith("densenet"));
                assertEquals("generated", detail.getString("recommendationStatus"));
                assertEquals("source_linked", detail.getJSONObject("generation").getString("evidenceStatus"));
                if (detail.getJSONObject("disease").getBoolean("uncertain"))
                    assertEquals("source_cards", detail.getJSONObject("generation").getString("origin"));
            }
            assertTrue(detail.getJSONObject("disease").has("confidence"));
            assertEquals("30s",detail.getJSONObject("survey").getString("ageBand"));
            JSONObject symptom = detail.getJSONObject("survey").getJSONObject("symptomProfile");
            assertEquals("occasional", symptom.getString("itch"));
            assertEquals("dry", symptom.getString("flaking"));
            assertTrue(symptom.getBoolean("recurringRedness"));
            assertFalse(symptom.getBoolean("visiblePlugs"));
            assertEquals("one_to_four_weeks", symptom.getString("onset"));
            assertEquals("cheeks", symptom.getJSONArray("areas").getString(0));
            if("COMPLETED".equals(detail.getString("status"))) assertTrue(MainActivity.showRecommendation(detail));
            else assertEquals("WITHHELD",detail.getString("status"));
            android.util.Log.i("SkinCareTest","status="+detail.getString("status")+"; recommendation="+detail.optString("recommendationStatus"));
            await("기록 삭제", 5000);
            onUi(()->click("기록 삭제"));
            var automation=getInstrumentation().getUiAutomation();
            android.view.accessibility.AccessibilityNodeInfo confirm=null;
            for(int attempt=0;attempt<30 && confirm==null;attempt++) {
                var dialog=automation.getRootInActiveWindow();
                if (dialog!=null) for(var node:dialog.findAccessibilityNodeInfosByText("삭제"))
                    if ("삭제".contentEquals(node.getText()==null ? "" : node.getText()) && node.isClickable()) confirm=node;
                if(confirm==null) SystemClock.sleep(100);
            }
            assertNotNull("history deletion confirmation",confirm);
            assertTrue(confirm.performAction(android.view.accessibility.AccessibilityNodeInfo.ACTION_CLICK));
            await("아직 분석 기록이 없어요.",10000);
            assertEquals(0,account.history(1).getJSONArray("items").length());
            var saved=new RefreshStore(app,BuildConfig.SPRING_URL);
            assertTrue(saved.hasSession());
            SpringClient reopened=new SpringClient(BuildConfig.SPRING_URL,saved);
            assertEquals(email,reopened.restore().getString("email"));
            reopened.logout();
            assertFalse(saved.hasSession());
        } finally {
            if(input.exists()) assertTrue(input.delete());
            account.login(email,password);
            account.deleteAccount();
            new RefreshStore(app,BuildConfig.SPRING_URL).clear();
        }
    }

    private void assertLiveRecommendationPaper(JSONObject detail) throws Exception {
        var ingredients = detail.getJSONObject("recommendation").getJSONArray("ingredients");
        for (String[] expected : new String[][] {
                {"세라마이드", "Su 외 · 민감성 피부의 세라마이드 NP 함유 크림 (2025)", "PMC12274965"},
                {"글리세린", "Giam 외 · 아토피 피부염의 목욕 후 보습 (2016)", "PMC4850335"},
        }) {
            for (int i = 0; i < ingredients.length(); i++) {
                JSONObject item = ingredients.getJSONObject(i);
                if (!expected[0].equals(item.getString("name"))) continue;
                assertTrue(item.getJSONObject("evidence").getJSONArray("sources").toString().contains(expected[2]));
                onUi(() -> {
                    getActivity().openReport(detail);
                    click("추천 자세히 보기");
                    click(expected[0] + " 근거 보기  ＋");
                });
                await("이번 추천에 연결된 근거", 3000);
                await("근거의 한계", 3000);
                assertPaperClick(expected[1], expected[2], "ingredient-paper");
                onUi(() -> { getActivity().openReport(detail); click("지난 분석 보기"); });
                return;
            }
        }
        fail("No reviewed paper was carried through the live recommendation");
    }

    private void assertPaperClick(String caption, String pmcId, String screenshot) throws Exception {
        onUi(() -> {
            Button link = button(caption);
            link.requestRectangleOnScreen(new android.graphics.Rect(0, 0, link.getWidth(), link.getHeight()), true);
        });
        captureScreen(screenshot);
        var filter = new android.content.IntentFilter(Intent.ACTION_VIEW);
        filter.addDataScheme("https");
        filter.addDataAuthority("pmc.ncbi.nlm.nih.gov", null);
        filter.addDataPath("/articles/" + pmcId + "/", android.os.PatternMatcher.PATTERN_LITERAL);
        var instrumentation = getInstrumentation();
        var monitor = instrumentation.addMonitor(filter, new android.app.Instrumentation.ActivityResult(Activity.RESULT_OK, null), true);
        try {
            onUi(() -> click(caption));
            assertEquals("Paper link must open its exact PMC full-text URL", 1, monitor.getHits());
            android.util.Log.i("SkinCareTest", screenshot + " opened " + pmcId);
        } finally {
            instrumentation.removeMonitor(monitor);
        }
    }
    private void assertFaceRejected(byte[] image) throws Exception {
        Photo photo=Photo.decode(android.graphics.ImageDecoder.createSource(java.nio.ByteBuffer.wrap(image)));
        try { photo.requireOneFace(); fail("Expected framing rejection"); }
        catch(IllegalArgumentException expected) {assertTrue(expected.getMessage().contains("한 사람"));}
    }
    private void onUi(Runnable work) { getInstrumentation().runOnMainSync(work); }
    private <T> List<T> views(Class<T> type) {
        List<T> found=new ArrayList<>();
        collect(getActivity().getWindow().getDecorView(),type,found); return found;
    }
    private <T> void collect(View v,Class<T> type,List<T> found) {
        if(type.isInstance(v)) found.add(type.cast(v));
        if(v instanceof ViewGroup) {
            ViewGroup group=(ViewGroup)v;
            for(int i=0;i<group.getChildCount();i++) collect(group.getChildAt(i),type,found);
        }
    }
    private Button button(String label) {
        for(Button b:views(Button.class)) if(label.contentEquals(b.getText())) return b;
        throw new AssertionError("Missing button "+label);
    }
    private void tab(String name) {
        for (View view : views(View.class)) {
            if (name.contentEquals(view.getContentDescription() == null ? "" : view.getContentDescription()) && view.isClickable()) {
                view.performClick();
                return;
            }
        }
        fail("Missing tab " + name);
    }

    public void testTrackingAndIngredientsMatchIOSNavigation() throws Exception {
        MainActivity app = getActivity();
        var user = new JSONObject().put("id", 9302).put("nickname", "시연");
        onUi(() -> app.signedIn("demo@example.invalid", user));
        await("오늘의 피부", 5000);
        onUi(() -> tab("추적"));
        await("피부 추적", 2000);
        onUi(() -> click("30일"));
        onUi(() -> assertTrue(button("30일").isSelected()));
        onUi(() -> tab("성분"));
        await("내 성분 후보", 3000);
        onUi(() -> tab("내 정보"));
        await("촬영 가이드 건너뛰기", 3000);
        onUi(() -> tab("홈"));
        await("오늘 사진 찍기", 3000);
    }

    public void testValidChartPointsAndBrightness() throws Exception {
        var data = new JSONObject("{\"from\":\"2026-12-01\",\"to\":\"2026-12-07\",\"points\":[{\"date\":\"2026-12-01\",\"value\":65},{\"date\":\"2026-12-02\",\"value\":101},{\"date\":\"2026-12-03\",\"value\":67}]}");
        MainActivity activity = getActivity();
        onUi(() -> {
            var graph = new SkinTrackingChart(activity, data, false, "종합");
            assertEquals("종합 점수, 12/1 65점, 12/3 67점", graph.getContentDescription());
        });
        byte[] frame = new byte[64 * 64];
        assertEquals(0, CaptureDialog.centralBrightness(frame, 64, 64));
        java.util.Arrays.fill(frame, (byte) 255);
        assertEquals(100, CaptureDialog.centralBrightness(frame, 64, 64));
        assertEquals(-1, CaptureDialog.centralBrightness(frame, 640, 640));
    }

    private void click(String label) {
        Button button = button(label);
        assertTrue("Disabled button " + label, button.isEnabled());
        button.performClick();
    }
    private boolean hasText(String text) {
        AtomicReference<Boolean> found=new AtomicReference<>(false);
        onUi(()->{for(TextView t:views(TextView.class)) if(text.contentEquals(t.getText())) found.set(true);});
        return found.get();
    }
    private void await(String label,long timeout) {
        long end=SystemClock.elapsedRealtime()+timeout;
        while(SystemClock.elapsedRealtime()<end) { if(hasText(label)) return; SystemClock.sleep(150); }
        fail("Missing screen element "+label);
    }
    private void captureScreen(String name) throws Exception {
        getInstrumentation().waitForIdleSync();
        AtomicReference<Bitmap> image=new AtomicReference<>();
        onUi(()->{
            View root=getActivity().getWindow().getDecorView().findViewById(android.R.id.content);
            Bitmap b=Bitmap.createBitmap(root.getWidth(),root.getHeight(),Bitmap.Config.ARGB_8888);
            root.draw(new Canvas(b)); image.set(b);
        });
        try(FileOutputStream f=new FileOutputStream(new File(getActivity().getCacheDir(),"mentor-"+name+".png"))) {
            image.get().compress(Bitmap.CompressFormat.PNG,100,f);
        }
    }
}
