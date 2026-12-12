package com.aiskincare.mobile;

import android.app.Activity;
import android.app.Dialog;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.DashPathEffect;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.os.SystemClock;
import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.face.FaceDetection;
import com.google.mlkit.vision.face.FaceDetector;
import com.google.mlkit.vision.face.FaceDetectorOptions;
import android.hardware.Camera;
import android.view.Gravity;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.TextView;
import java.util.Comparator;
import java.util.List;
import java.util.function.Consumer;

/** In-app preview and JPEG callback. Capture never writes the original to the gallery or disk. */
@SuppressWarnings("deprecation")
final class CaptureDialog extends Dialog implements SurfaceHolder.Callback {
    private final Activity host;
    private final int facing;
    private final Consumer<byte[]> onPhoto;
    private final Consumer<String> onError;
    private final SurfaceView preview;
    private final Button shutter;
    private final TextView brightness;
    private double smoothedBrightness = Double.NaN;
    private Camera camera;
    private final boolean side;
    private FaceDetector detector;
    private boolean processing, capturing;
    private long alignedSince, lastReady, lastFrame;
    private int cameraId = -1;

    CaptureDialog(Activity host, boolean rear, Consumer<byte[]> onPhoto, Consumer<String> onError) {
        this(host, rear, false, onPhoto, onError);
    }

    CaptureDialog(Activity host, boolean rear, boolean side, Consumer<byte[]> onPhoto, Consumer<String> onError) {
        super(host, android.R.style.Theme_Material_NoActionBar_Fullscreen);
        this.host = host;
        this.side = side;
        this.facing = rear ? Camera.CameraInfo.CAMERA_FACING_BACK : Camera.CameraInfo.CAMERA_FACING_FRONT;
        this.onPhoto = onPhoto;
        this.onError = onError;
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        AppStyle style = new AppStyle(host);
        FrameLayout frame = new FrameLayout(host);
        frame.setBackgroundColor(Color.BLACK);
        preview = new SurfaceView(host);
        frame.addView(preview);
        frame.addView(new View(host) {
            final Paint pen = new Paint(Paint.ANTI_ALIAS_FLAG);
            final Path mask = new Path();
            final DashPathEffect dash = new DashPathEffect(new float[]{style.dp(7), style.dp(5)}, 0);
            @Override protected void onDraw(Canvas canvas) {
                RectF oval = FaceFrame.guide(getWidth(),getHeight());
                mask.reset();
                mask.setFillType(Path.FillType.EVEN_ODD);
                mask.addRect(0, 0, getWidth(), getHeight(), Path.Direction.CW);
                mask.addOval(oval, Path.Direction.CW);
                pen.setPathEffect(null);
                pen.setStyle(Paint.Style.FILL);
                pen.setColor(0x70000000);
                canvas.drawPath(mask, pen);
                pen.setStyle(Paint.Style.STROKE);
                pen.setColor(Color.WHITE);
                pen.setStrokeWidth(style.dp(2));
                pen.setPathEffect(dash);
                canvas.drawOval(oval, pen);
            }
        });
        TextView hint = style.text(side ? "얼굴 전체와 한쪽 볼이 보이게 돌려 주세요" : "양쪽 볼이 보이게 정면을 맞춰 주세요", 16, Color.WHITE, 500);
        hint.setGravity(Gravity.CENTER);
        hint.setPadding(style.dp(56), style.dp(24), style.dp(56), style.dp(16));
        frame.addView(hint, new FrameLayout.LayoutParams(-1,-2,Gravity.TOP));
        Button close = style.button("×", 48);
        style.type(close, 26, Color.WHITE, 400);
        style.actionSurface(close, 0x44000000, 24, false);
        close.setContentDescription("닫기");
        close.setOnClickListener(v -> dismiss());
        FrameLayout.LayoutParams closePlacement = new FrameLayout.LayoutParams(style.dp(48), style.dp(48), Gravity.TOP | Gravity.END);
        closePlacement.setMargins(0, style.dp(12), style.dp(12), 0);
        frame.addView(close, closePlacement);
        brightness = style.text("밝기를 재는 중이에요", 15, Color.WHITE, 600);
        brightness.setGravity(Gravity.CENTER);
        brightness.setBackground(style.surface(0xcc171717, 16, false));
        brightness.setPadding(style.dp(12), style.dp(8), style.dp(12), style.dp(8));
        FrameLayout.LayoutParams meter = new FrameLayout.LayoutParams(-2, -2, Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
        meter.bottomMargin = style.dp(128);
        frame.addView(brightness, meter);
        shutter = style.button("", 68);
        shutter.setContentDescription("사진 촬영");
        shutter.setEnabled(false);
        style.actionSurface(shutter, Color.WHITE, 34, false);
        FrameLayout.LayoutParams bottom = new FrameLayout.LayoutParams(style.dp(68), style.dp(68), Gravity.BOTTOM | Gravity.CENTER_HORIZONTAL);
        bottom.bottomMargin = style.dp(48);
        frame.addView(shutter, bottom);
        shutter.setOnClickListener(v -> {
            if (!shutter.isEnabled() || capturing || SystemClock.elapsedRealtime()-lastReady>1000) return;
            capturing=true;
            shutter.setEnabled(false);
            try {
                camera.takePicture(null, null, (data, source) -> {
                    if (!isShowing()) return;
                    dismiss();
                    if (data != null) onPhoto.accept(data);
                    else onError.accept("촬영한 사진을 읽을 수 없어요.");
                });
            } catch (RuntimeException e) { fail(); }
        });
        preview.getHolder().addCallback(this);
        setContentView(frame);
    }

    @Override public void surfaceCreated(SurfaceHolder holder) {
        Camera.CameraInfo info = new Camera.CameraInfo();
        try {
            for (int i=0; i<Camera.getNumberOfCameras(); i++) {
                Camera.getCameraInfo(i, info);
                if (info.facing == facing) { cameraId = i; break; }
            }
            if (cameraId < 0) { fail(); return; }
            camera = Camera.open(cameraId);
            int degrees = host.getWindowManager().getDefaultDisplay().getRotation() * 90;
            boolean front = facing == Camera.CameraInfo.CAMERA_FACING_FRONT;
            int rotation = (info.orientation + (front ? degrees : -degrees) + 360) % 360;
            camera.setDisplayOrientation(front ? (360 - rotation) % 360 : rotation);
            Camera.Parameters params = camera.getParameters();
            List<Camera.Size> sizes = params.getSupportedPictureSizes();
            Camera.Size photo = sizes.stream().filter(s -> Math.min(s.width,s.height) >= 720)
                    .min(Comparator.comparingLong(s -> Math.abs((long)s.width*s.height - 2_100_000L)))
                    .orElseThrow(IllegalStateException::new);
            params.setPictureSize(photo.width, photo.height);
            params.setRotation(rotation); params.setJpegQuality(90);
            List<String> modes = params.getSupportedFocusModes();
            if (modes != null && modes.contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE))
                params.setFocusMode(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE);
            Camera.Size size = params.getSupportedPreviewSizes().stream().min(Comparator.comparingDouble(s ->
                    Math.abs((double)s.width/s.height - (double)photo.width/photo.height)
                    + Math.abs(s.width - 1280) * .00001)).get();
            params.setPreviewSize(size.width, size.height);
            params.setPreviewFormat(android.graphics.ImageFormat.NV21);
            camera.setParameters(params);
            FrameLayout parent = (FrameLayout) preview.getParent();
            int w = rotation % 180 == 0 ? size.width : size.height;
            int h = rotation % 180 == 0 ? size.height : size.width;
            float scale = Math.min((float)parent.getWidth()/w,(float)parent.getHeight()/h);
            preview.setLayoutParams(new FrameLayout.LayoutParams(Math.round(w*scale),Math.round(h*scale),Gravity.CENTER));
            camera.setPreviewDisplay(holder);
            detector=FaceDetection.getClient(new FaceDetectorOptions.Builder()
                    .setPerformanceMode(FaceDetectorOptions.PERFORMANCE_MODE_FAST).build());
            camera.setPreviewCallback((data,source)->track(data,source,size,rotation,front));
            camera.startPreview();
        } catch (Exception error) { fail(); }
    }
    private void track(byte[] data, Camera source, Camera.Size size, int rotation, boolean front) {
        long now=SystemClock.elapsedRealtime();
        if (camera!=source || detector==null || capturing || processing || now-lastFrame<120) return;
        processing=true; lastFrame=now;
        // NV21 starts with one luma byte per pixel. Sample the central guide on the uncropped preview.
        int percent = centralBrightness(data, size.width, size.height);
        smoothedBrightness = Double.isNaN(smoothedBrightness) ? percent : .35 * percent + .65 * smoothedBrightness;
        int light = (int) Math.round(smoothedBrightness);
        boolean usableLight = percent >= 0 && light >= 35 && light <= 80;
        String level = light < 35 ? "어두움" : light > 80 ? "밝음" : "적정";
        brightness.setText(host.getString(R.string.camera_light, light, level));
        if (!usableLight) shutter.setEnabled(false);
        var image=InputImage.fromByteArray(data.clone(),size.width,size.height,rotation,InputImage.IMAGE_FORMAT_NV21);
        detector.process(image).addOnCompleteListener(result->{
            processing=false;
            if(camera!=source || capturing) return;
            boolean aligned=false;
            if(result.isSuccessful() && result.getResult().size()==1){
                var face=result.getResult().get(0);
                RectF box=new RectF(face.getBoundingBox());
                int w=rotation%180==0?size.width:size.height;
                int h=rotation%180==0?size.height:size.width;
                if(front) box.set(w-box.right,box.top,w-box.left,box.bottom);
                float sx=(float)preview.getWidth()/w, sy=(float)preview.getHeight()/h;
                box.set(box.left*sx,box.top*sy,box.right*sx,box.bottom*sy);
                box.offset(preview.getLeft(),preview.getTop());
                View parent=(View)preview.getParent();
                aligned=FaceFrame.aligned(box,FaceFrame.guide(parent.getWidth(),parent.getHeight()),
                        face.getHeadEulerAngleY(),face.getHeadEulerAngleZ(),side);
            }
            long stamp=SystemClock.elapsedRealtime();
            aligned = aligned && usableLight;
            if(!aligned || stamp-lastReady>1000) alignedSince=0;
            if(aligned){ if(alignedSince==0) alignedSince=stamp; lastReady=stamp; }
            shutter.setEnabled(aligned && stamp-alignedSince>=500);
        });
    }
    static int centralBrightness(byte[] nv21, int width, int height) {
        if (width < 2 || height < 2 || (long) width * height > nv21.length) return -1;
        long sum = 0, count = 0;
        for (int y = height / 4; y < 3 * height / 4; y += 8) {
            for (int x = width / 4; x < 3 * width / 4; x += 8) {
                sum += nv21[y * width + x] & 255;
                count++;
            }
        }
        return count == 0 ? -1 : (int) Math.round(sum * 100.0 / (count * 255.0));
    }

    private void fail() {
        dismiss(); onError.accept("선택한 카메라를 열지 못했어요. 다른 카메라나 앨범을 이용해 주세요.");
    }
    @Override public void surfaceChanged(SurfaceHolder holder, int format, int w, int h) {}
    @Override public void surfaceDestroyed(SurfaceHolder holder) { release(); }
    @Override public void dismiss() { release(); super.dismiss(); }
    private void release() {
        shutter.setEnabled(false);
        if (camera != null) { camera.setPreviewCallback(null); camera.release(); camera = null; }
        if (detector != null) { detector.close(); detector=null; }
    }
}
