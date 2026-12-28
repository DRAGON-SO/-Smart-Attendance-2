package com.salman.attendance;

import android.Manifest;
import android.app.Activity;
import android.content.Intent;
import android.content.SharedPreferences;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Color;
import android.graphics.ImageFormat;
import android.graphics.Matrix;
import android.graphics.Rect;
import android.graphics.SurfaceTexture;
import android.graphics.YuvImage;
import android.hardware.camera2.CameraAccessException;
import android.hardware.camera2.CameraCaptureSession;
import android.hardware.camera2.CameraCharacteristics;
import android.hardware.camera2.CameraDevice;
import android.hardware.camera2.CameraManager;
import android.hardware.camera2.CaptureRequest;
import android.media.ExifInterface;
import android.media.Image;
import android.media.ImageReader;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.HandlerThread;
import android.provider.MediaStore;
import android.view.Gravity;
import android.view.Surface;
import android.view.TextureView;
import android.view.View;
import android.widget.Button;
import android.widget.EditText;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.InputStream;
import java.nio.ByteBuffer;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Collections;
import java.util.Date;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/**
 * Core-test build: proves the face-recognition heart on Salman's phone
 * before the full attendance app is built around it.
 * Enroll a student from a photo, then match a new capture instantly.
 */
public class MainActivity extends Activity {

    // Calibrated on desktop LFW pairs + Salman's own photos (see README).
    static final float CONFIDENT = 0.35f;
    static final float UNCERTAIN = 0.22f;

    private static final int REQ_ENROLL_CAM = 1, REQ_ENROLL_GAL = 2;
    private static final int REQ_TEST_CAM = 3, REQ_TEST_GAL = 4;
    private static final int REQ_PERM = 10;

    private FaceEngine engine;
    private Store store;
    private SharedPreferences prefs;
    private boolean arabic = true;
    private boolean dark = false;

    private LinearLayout root;
    private EditText nameInput;
    private TextView studentsView;
    private TextView resultView;
    private ImageView previewView;
    private TextureView textureView;
    private TextView liveView;

    private File captureFile;
    private int pendingRequest = -1;

    // Live scan
    private CameraDevice camera;
    private ImageReader reader;
    private HandlerThread camThread;
    private Handler camHandler;
    private volatile boolean liveRunning = false;
    private volatile long lastFrameMs = 0;
    private final Set<String> liveRecorded = new HashSet<>();

    private String t(String ar, String en) { return arabic ? ar : en; }

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        prefs = getSharedPreferences("settings", MODE_PRIVATE);
        arabic = prefs.getBoolean("arabic", true);
        dark = prefs.getBoolean("dark", false);
        store = new Store(this);
        new Thread(() -> {
            try {
                engine = new FaceEngine(this);
                runOnUiThread(() -> setResult(t("النموذج جاهز على الجهاز. سجّل طالباً بصورة ثم اختبر المطابقة.",
                        "Model ready on device. Enroll a student, then test matching.")));
            } catch (Exception e) {
                runOnUiThread(() -> setResult(t("فشل تحميل النموذج: ", "Model load failed: ") + e.getMessage()));
            }
        }).start();
        buildUi();
    }

    private int bg() { return dark ? Color.rgb(18, 18, 22) : Color.rgb(250, 250, 247); }
    private int fg() { return dark ? Color.rgb(240, 240, 235) : Color.rgb(25, 25, 30); }
    private int accent() { return Color.rgb(140, 170, 0); }

    private TextView label(String text, float size, boolean bold) {
        TextView v = new TextView(this);
        v.setText(text);
        v.setTextSize(size);
        v.setTextColor(fg());
        if (bold) v.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
        v.setPadding(0, 10, 0, 4);
        return v;
    }

    private Button button(String text, View.OnClickListener click) {
        Button b = new Button(this);
        b.setText(text);
        b.setAllCaps(false);
        b.setTextSize(16);
        b.setOnClickListener(click);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT);
        lp.setMargins(0, 6, 0, 6);
        b.setLayoutParams(lp);
        return b;
    }

    private void buildUi() {
        getWindow().getDecorView().setLayoutDirection(arabic ? View.LAYOUT_DIRECTION_RTL : View.LAYOUT_DIRECTION_LTR);
        root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(bg());
        root.setPadding(36, 36, 36, 36);

        TextView title = label(t("رصد الغياب — اختبار التعرف على الوجوه", "Attendance — Face Recognition Core Test"), 21, true);
        title.setGravity(Gravity.CENTER);
        root.addView(title);
        TextView sub = label(t("نسخة اختبار للقلب فقط: تسجيل بصورة ثم مطابقة فورية على الجهاز، دون إنترنت.",
                "Core test only: enroll by photo, then instant on-device matching, no internet."), 14, false);
        sub.setGravity(Gravity.CENTER);
        root.addView(sub);

        LinearLayout toggles = new LinearLayout(this);
        toggles.setOrientation(LinearLayout.HORIZONTAL);
        Button langBtn = button(arabic ? "English" : "العربية", v -> {
            arabic = !arabic;
            prefs.edit().putBoolean("arabic", arabic).apply();
            buildUi();
        });
        Button darkBtn = button(dark ? t("الوضع النهاري", "Light mode") : t("الوضع الليلي", "Dark mode"), v -> {
            dark = !dark;
            prefs.edit().putBoolean("dark", dark).apply();
            buildUi();
        });
        langBtn.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        darkBtn.setLayoutParams(new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1));
        toggles.addView(langBtn);
        toggles.addView(darkBtn);
        root.addView(toggles);

        root.addView(label(t("١) تسجيل طالب", "1) Enroll student"), 18, true));
        nameInput = new EditText(this);
        nameInput.setHint(t("اسم الطالب", "Student name"));
        nameInput.setTextColor(fg());
        root.addView(nameInput);
        root.addView(button(t("تسجيل بصورة من الكاميرا", "Enroll with camera photo"), v -> startCapture(REQ_ENROLL_CAM)));
        root.addView(button(t("تسجيل بصورة من المعرض", "Enroll from gallery"), v -> startGallery(REQ_ENROLL_GAL)));
        studentsView = label("", 15, false);
        root.addView(studentsView);
        root.addView(button(t("حذف كل الطلاب المسجلين", "Delete all enrolled students"), v -> {
            store.students.clear();
            store.save();
            refreshStudents();
            setResult(t("حُذف كل المسجلين.", "All enrolled students deleted."));
        }));

        root.addView(label(t("٢) اختبار المطابقة", "2) Test matching"), 18, true));
        root.addView(button(t("التقط صورة جديدة للمطابقة", "Capture new photo to match"), v -> startCapture(REQ_TEST_CAM)));
        root.addView(button(t("اختر صورة من المعرض للمطابقة", "Pick gallery photo to match"), v -> startGallery(REQ_TEST_GAL)));

        previewView = new ImageView(this);
        previewView.setLayoutParams(new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 420));
        previewView.setScaleType(ImageView.ScaleType.CENTER_INSIDE);
        root.addView(previewView);
        resultView = label("", 16, true);
        root.addView(resultView);

        root.addView(label(t("٣) مسح مباشر بالكاميرا", "3) Live camera scan"), 18, true));
        textureView = new TextureView(this);
        textureView.setLayoutParams(new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT, 700));
        root.addView(textureView);
        liveView = label("", 16, true);
        root.addView(liveView);
        root.addView(button(t("بدء المسح المباشر", "Start live scan"), v -> startLive()));
        root.addView(button(t("إيقاف المسح", "Stop scan"), v -> stopLive()));

        ScrollView scroll = new ScrollView(this);
        scroll.addView(root);
        setContentView(scroll);
        refreshStudents();
    }

    private void refreshStudents() {
        if (studentsView == null) return;
        if (store.students.isEmpty()) {
            studentsView.setText(t("لا طلاب مسجلين بعد.", "No students enrolled yet."));
            return;
        }
        StringBuilder sb = new StringBuilder();
        for (Store.Student st : store.students) {
            sb.append("• ").append(st.name).append(" — ")
                    .append(st.embeddings.size()).append(t(" صورة", " photo(s)")).append("\n");
        }
        studentsView.setText(sb.toString().trim());
    }

    private void setResult(String s) { if (resultView != null) resultView.setText(s); }

    private boolean ensurePerm(String perm) {
        if (checkSelfPermission(perm) == PackageManager.PERMISSION_GRANTED) return true;
        requestPermissions(new String[]{perm}, REQ_PERM);
        return false;
    }

    private void startCapture(int req) {
        if (!ensurePerm(Manifest.permission.CAMERA)) { pendingRequest = req; return; }
        captureFile = new File(getCacheDir(), "capture_" + System.currentTimeMillis() + ".jpg");
        Uri uri = Uri.parse("content://com.salman.attendance.shared/" + captureFile.getName());
        Intent intent = new Intent(MediaStore.ACTION_IMAGE_CAPTURE);
        intent.putExtra(MediaStore.EXTRA_OUTPUT, uri);
        intent.addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION | Intent.FLAG_GRANT_READ_URI_PERMISSION);
        startActivityForResult(intent, req);
    }

    private void startGallery(int req) {
        Intent intent = new Intent(Intent.ACTION_GET_CONTENT);
        intent.setType("image/*");
        startActivityForResult(Intent.createChooser(intent, t("اختر صورة", "Pick image")), req);
    }

    @Override
    public void onRequestPermissionsResult(int code, String[] perms, int[] results) {
        super.onRequestPermissionsResult(code, perms, results);
        if (code == REQ_PERM && results.length > 0 && results[0] == PackageManager.PERMISSION_GRANTED) {
            if (pendingRequest == REQ_ENROLL_CAM || pendingRequest == REQ_TEST_CAM) startCapture(pendingRequest);
            else if (pendingRequest == -2) startLive();
            pendingRequest = -1;
        }
    }

    @Override
    protected void onActivityResult(int req, int result, Intent data) {
        super.onActivityResult(req, result, data);
        if (result != RESULT_OK) return;
        Bitmap bmp = null;
        try {
            if (req == REQ_ENROLL_CAM || req == REQ_TEST_CAM) {
                bmp = decodeFile(captureFile);
            } else if (data != null && data.getData() != null) {
                bmp = decodeUri(data.getData());
            }
        } catch (Exception e) {
            setResult(t("تعذر قراءة الصورة: ", "Could not read image: ") + e.getMessage());
        }
        if (bmp == null) return;
        final Bitmap image = bmp;
        final boolean enroll = (req == REQ_ENROLL_CAM || req == REQ_ENROLL_GAL);
        setResult(t("جارٍ تحليل الوجه…", "Analyzing face…"));
        new Thread(() -> {
            if (engine == null) {
                runOnUiThread(() -> setResult(t("النموذج لم يجهز بعد، انتظر ثانية.", "Model not ready yet.")));
                return;
            }
            long t0 = System.currentTimeMillis();
            List<FaceEngine.Face> faces = engine.analyze(image);
            long ms = System.currentTimeMillis() - t0;
            runOnUiThread(() -> {
                if (faces.isEmpty()) {
                    previewView.setImageBitmap(image);
                    setResult(t("لم يُكتشف وجه واضح. قرّب الوجه وحسّن الإضاءة وحاول ثانية.",
                            "No clear face detected. Move closer, improve light, retry."));
                    return;
                }
                FaceEngine.Face face = faces.get(0);
                previewView.setImageBitmap(face.crop);
                if (enroll) enrollFace(face, ms);
                else matchFace(face, ms);
            });
        }).start();
    }

    private void enrollFace(FaceEngine.Face face, long ms) {
        String name = nameInput.getText().toString().trim();
        if (name.isEmpty()) {
            setResult(t("اكتب اسم الطالب أولاً ثم أعد التسجيل.", "Enter the student name first, then enroll again."));
            return;
        }
        Store.Student st = store.findOrCreate(name);
        st.embeddings.add(face.embedding);
        store.save();
        refreshStudents();
        setResult(t("سُجّل ", "Enrolled ") + name + t(" بنجاح (", " (") + st.embeddings.size()
                + t(" صورة). زمن التحليل ", " photo(s)). Analysis took ") + ms + t(" مللي ثانية.",
                " ms."));
    }

    static class Match {
        String name; float sim;
    }

    private List<Match> rank(float[] emb) {
        List<Match> out = new ArrayList<>();
        for (Store.Student st : store.students) {
            float best = -1;
            for (float[] e : st.embeddings) best = Math.max(best, FaceEngine.cosine(emb, e));
            Match m = new Match();
            m.name = st.name; m.sim = best;
            out.add(m);
        }
        Collections.sort(out, (a, b) -> Float.compare(b.sim, a.sim));
        return out;
    }

    private String verdict(float sim) {
        if (sim >= CONFIDENT) return t("مطابق واثق ✅ يُسجَّل حاضراً فوراً", "Confident match ✅ recorded present instantly");
        if (sim >= UNCERTAIN) return t("غير مؤكد ⚠️ يحتاج تأكيداً يدوياً", "Uncertain ⚠️ needs manual confirmation");
        return t("لا مطابقة ❌", "No match ❌");
    }

    private void matchFace(FaceEngine.Face face, long ms) {
        if (store.students.isEmpty()) {
            setResult(t("سجّل طالباً واحداً على الأقل أولاً.", "Enroll at least one student first."));
            return;
        }
        List<Match> ranked = rank(face.embedding);
        Match best = ranked.get(0);
        StringBuilder sb = new StringBuilder();
        sb.append(t("أقرب طالب: ", "Closest student: ")).append(best.name)
                .append(" — ").append(Math.round(best.sim * 100)).append("%\n")
                .append(verdict(best.sim)).append("\n");
        if (ranked.size() > 1) {
            sb.append(t("الثاني: ", "Second: ")).append(ranked.get(1).name)
                    .append(" — ").append(Math.round(ranked.get(1).sim * 100)).append("%\n");
        }
        sb.append(t("زمن التحليل: ", "Analysis time: ")).append(ms).append(t(" مللي ثانية", " ms"));
        setResult(sb.toString());
    }

    private Bitmap decodeFile(File f) throws Exception {
        Bitmap bmp = BitmapFactory.decodeFile(f.getAbsolutePath());
        ExifInterface exif = new ExifInterface(f.getAbsolutePath());
        int ori = exif.getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL);
        int deg = ori == ExifInterface.ORIENTATION_ROTATE_90 ? 90
                : ori == ExifInterface.ORIENTATION_ROTATE_180 ? 180
                : ori == ExifInterface.ORIENTATION_ROTATE_270 ? 270 : 0;
        if (deg != 0 && bmp != null) {
            Matrix m = new Matrix();
            m.postRotate(deg);
            bmp = Bitmap.createBitmap(bmp, 0, 0, bmp.getWidth(), bmp.getHeight(), m, true);
        }
        return downscale(bmp);
    }

    private Bitmap decodeUri(Uri uri) throws Exception {
        try (InputStream in = getContentResolver().openInputStream(uri)) {
            return downscale(BitmapFactory.decodeStream(in));
        }
    }

    private Bitmap downscale(Bitmap bmp) {
        if (bmp == null) return null;
        int max = 1280;
        int w = bmp.getWidth(), h = bmp.getHeight();
        if (Math.max(w, h) <= max) return bmp;
        float s = (float) max / Math.max(w, h);
        return Bitmap.createScaledBitmap(bmp, Math.round(w * s), Math.round(h * s), true);
    }

    // ---------- Live scan (Camera2) ----------

    private void startLive() {
        if (liveRunning) return;
        if (!ensurePerm(Manifest.permission.CAMERA)) { pendingRequest = -2; return; }
        if (engine == null) {
            Toast.makeText(this, t("النموذج لم يجهز بعد", "Model not ready"), Toast.LENGTH_SHORT).show();
            return;
        }
        liveRecorded.clear();
        camThread = new HandlerThread("camera");
        camThread.start();
        camHandler = new Handler(camThread.getLooper());
        if (textureView.isAvailable()) openCamera();
        else textureView.setSurfaceTextureListener(new TextureView.SurfaceTextureListener() {
            @Override public void onSurfaceTextureAvailable(SurfaceTexture st, int w, int h) { openCamera(); }
            @Override public void onSurfaceTextureSizeChanged(SurfaceTexture st, int w, int h) {}
            @Override public boolean onSurfaceTextureDestroyed(SurfaceTexture st) { return true; }
            @Override public void onSurfaceTextureUpdated(SurfaceTexture st) {}
        });
    }

    private void openCamera() {
        try {
            CameraManager cm = (CameraManager) getSystemService(CAMERA_SERVICE);
            String chosen = null;
            int chosenFacing = CameraCharacteristics.LENS_FACING_FRONT;
            for (String id : cm.getCameraIdList()) {
                CameraCharacteristics ch = cm.getCameraCharacteristics(id);
                Integer facing = ch.get(CameraCharacteristics.LENS_FACING);
                if (facing != null && facing == CameraCharacteristics.LENS_FACING_FRONT) {
                    chosen = id; chosenFacing = facing; break;
                }
                if (chosen == null) { chosen = id; chosenFacing = facing == null ? 1 : facing; }
            }
            if (chosen == null) return;
            reader = ImageReader.newInstance(640, 480, ImageFormat.YUV_420_888, 2);
            reader.setOnImageAvailableListener(r -> {
                Image image = r.acquireLatestImage();
                if (image == null) return;
                long now = System.currentTimeMillis();
                if (!liveRunning || now - lastFrameMs < 500) { image.close(); return; }
                lastFrameMs = now;
                Bitmap frame = yuvToBitmap(image);
                image.close();
                if (frame != null) processLiveFrame(frame);
            }, camHandler);
            final int facing = chosenFacing;
            cm.openCamera(chosen, new CameraDevice.StateCallback() {
                @Override public void onOpened(CameraDevice dev) {
                    camera = dev;
                    createSession(facing);
                }
                @Override public void onDisconnected(CameraDevice dev) { dev.close(); }
                @Override public void onError(CameraDevice dev, int err) { dev.close(); }
            }, camHandler);
            liveRunning = true;
            runOnUiThread(() -> liveView.setText(t("المسح المباشر يعمل… وجّه الكاميرا لوجه الطالب.",
                    "Live scan running… point the camera at the student's face.")));
        } catch (CameraAccessException | SecurityException e) {
            runOnUiThread(() -> liveView.setText(t("تعذر فتح الكاميرا: ", "Camera failed: ") + e.getMessage()));
        }
    }

    private void createSession(int facing) {
        try {
            SurfaceTexture st = textureView.getSurfaceTexture();
            st.setDefaultBufferSize(640, 480);
            Surface preview = new Surface(st);
            List<Surface> surfaces = Arrays.asList(preview, reader.getSurface());
            camera.createCaptureSession(surfaces, new CameraCaptureSession.StateCallback() {
                @Override public void onConfigured(CameraCaptureSession session) {
                    try {
                        CaptureRequest.Builder req = camera.createCaptureRequest(CameraDevice.TEMPLATE_PREVIEW);
                        req.addTarget(preview);
                        req.addTarget(reader.getSurface());
                        session.setRepeatingRequest(req.build(), null, camHandler);
                    } catch (CameraAccessException ignored) {}
                }
                @Override public void onConfigureFailed(CameraCaptureSession session) {}
            }, camHandler);
        } catch (CameraAccessException ignored) {}
    }

    private Bitmap yuvToBitmap(Image image) {
        try {
            Image.Plane[] planes = image.getPlanes();
            ByteBuffer y = planes[0].getBuffer(), u = planes[1].getBuffer(), v = planes[2].getBuffer();
            int ySize = y.remaining(), uSize = u.remaining(), vSize = v.remaining();
            byte[] nv21 = new byte[ySize + uSize + vSize];
            y.get(nv21, 0, ySize);
            v.get(nv21, ySize, vSize);
            u.get(nv21, ySize + vSize, uSize);
            YuvImage yuv = new YuvImage(nv21, ImageFormat.NV21, image.getWidth(), image.getHeight(), null);
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            yuv.compressToJpeg(new Rect(0, 0, image.getWidth(), image.getHeight()), 80, out);
            byte[] jpeg = out.toByteArray();
            Bitmap bmp = BitmapFactory.decodeByteArray(jpeg, 0, jpeg.length);
            if (bmp == null) return null;
            Matrix m = new Matrix();
            m.postRotate(90); // typical portrait sensor orientation
            return Bitmap.createBitmap(bmp, 0, 0, bmp.getWidth(), bmp.getHeight(), m, true);
        } catch (Exception e) {
            return null;
        }
    }

    private void processLiveFrame(Bitmap frame) {
        if (engine == null || store.students.isEmpty()) return;
        List<FaceEngine.Face> faces = engine.analyze(frame);
        if (faces.isEmpty()) {
            runOnUiThread(() -> liveView.setText(t("لا وجه في الإطار…", "No face in frame…")));
            return;
        }
        List<Match> ranked = rank(faces.get(0).embedding);
        Match best = ranked.get(0);
        String time = new SimpleDateFormat("HH:mm:ss", Locale.US).format(new Date());
        String msg;
        if (best.sim >= CONFIDENT) {
            boolean first = liveRecorded.add(best.name);
            msg = "✅ " + best.name + " — " + Math.round(best.sim * 100) + "% — "
                    + (first ? t("سُجّل حاضراً ", "Recorded present ") + time
                             : t("مسجل من قبل في هذه الجلسة", "Already recorded this session"));
        } else if (best.sim >= UNCERTAIN) {
            msg = "⚠️ " + t("ربما ", "Maybe ") + best.name + " — " + Math.round(best.sim * 100)
                    + t("% — قرّب الوجه", "% — move closer");
        } else {
            msg = t("وجه غير معروف — أقرب تشابه ", "Unknown face — closest ") + Math.round(best.sim * 100) + "%";
        }
        final String text = msg;
        runOnUiThread(() -> liveView.setText(text));
    }

    private void stopLive() {
        liveRunning = false;
        try { if (camera != null) camera.close(); } catch (Exception ignored) {}
        camera = null;
        try { if (reader != null) reader.close(); } catch (Exception ignored) {}
        reader = null;
        if (camThread != null) camThread.quitSafely();
        camThread = null;
        if (liveView != null) liveView.setText(t("توقف المسح.", "Scan stopped."));
    }

    @Override
    protected void onPause() {
        super.onPause();
        stopLive();
    }
}
