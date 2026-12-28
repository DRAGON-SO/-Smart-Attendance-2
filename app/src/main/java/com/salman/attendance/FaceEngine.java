package com.salman.attendance;

import android.content.Context;
import android.content.res.AssetFileDescriptor;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Matrix;
import android.graphics.RectF;

import org.tensorflow.lite.Interpreter;

import java.io.FileInputStream;
import java.io.IOException;
import java.nio.ByteBuffer;
import java.nio.ByteOrder;
import java.nio.MappedByteBuffer;
import java.nio.channels.FileChannel;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;

/**
 * On-device face pipeline, no network, no telemetry:
 *  1) BlazeFace short-range (MediaPipe, Apache-2.0) detects faces + keypoints.
 *  2) MobileFaceNet (Qualcomm AI Hub export, Apache-2.0) maps a 112x112
 *     face crop to a 128-dim embedding.
 *  3) Cosine similarity against stored embeddings.
 */
public class FaceEngine {

    public static class Face {
        public float score;
        public RectF box; // in source bitmap coordinates
        public float[][] keypoints; // right eye, left eye, nose, mouth, right ear, left ear
        public Bitmap crop; // 112x112 crop fed to the recognizer
        public float[] embedding; // L2-normalized, 128-dim
    }

    private final Interpreter detector;
    private final Interpreter recognizer;
    private final float[][] anchors; // [896][cx,cy]

    // Faces are aligned by eye+nose keypoints to the ArcFace 112x112
    // template before embedding. Desktop calibration (80 LFW pairs):
    // aligned crops separated identities perfectly, loose box crops did not.

    public FaceEngine(Context ctx) throws IOException {
        Interpreter.Options opts = new Interpreter.Options();
        opts.setNumThreads(4);
        detector = new Interpreter(loadModel(ctx, "blaze_face_short_range.tflite"), opts);
        recognizer = new Interpreter(loadModel(ctx, "mobilefacenet.tflite"), opts);
        anchors = buildAnchors();
    }

    private static MappedByteBuffer loadModel(Context ctx, String name) throws IOException {
        AssetFileDescriptor fd = ctx.getAssets().openFd(name);
        FileInputStream in = new FileInputStream(fd.getFileDescriptor());
        return in.getChannel().map(FileChannel.MapMode.READ_ONLY, fd.getStartOffset(), fd.getDeclaredLength());
    }

    /** MediaPipe SSD anchors for BlazeFace short-range (128x128 input). */
    private static float[][] buildAnchors() {
        int[] strides = {8, 16, 16, 16};
        double minScale = 0.1484375, maxScale = 0.75;
        int n = strides.length;
        List<float[]> out = new ArrayList<>();
        int layer = 0;
        while (layer < n) {
            List<Double> scales = new ArrayList<>();
            int last = layer;
            while (last < n && strides[last] == strides[layer]) {
                double s = minScale + (maxScale - minScale) * last / (n - 1);
                scales.add(s);
                double sNext = (last < n - 1) ? minScale + (maxScale - minScale) * (last + 1) / (n - 1) : 1.0;
                scales.add(Math.sqrt(s * sNext));
                last++;
            }
            int fm = (int) Math.ceil(128.0 / strides[layer]);
            for (int y = 0; y < fm; y++) {
                for (int x = 0; x < fm; x++) {
                    for (int i = 0; i < scales.size(); i++) {
                        out.add(new float[]{(x + 0.5f) / fm, (y + 0.5f) / fm});
                    }
                }
            }
            layer = last;
        }
        return out.toArray(new float[0][]);
    }

    /** Detect faces, largest first, each with embedding computed. */
    public synchronized List<Face> analyze(Bitmap src) {
        List<Face> faces = detect(src);
        for (Face f : faces) {
            f.crop = alignedCrop(src, f);
            f.embedding = embed(f.crop);
        }
        return faces;
    }

    public synchronized List<Face> detect(Bitmap src) {
        int w = src.getWidth(), h = src.getHeight();
        float s = 128f / Math.max(w, h);
        int nw = Math.max(1, Math.round(w * s)), nh = Math.max(1, Math.round(h * s));
        int padX = (128 - nw) / 2, padY = (128 - nh) / 2;
        Bitmap canvasBmp = Bitmap.createBitmap(128, 128, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(canvasBmp);
        canvas.drawColor(Color.BLACK);
        canvas.drawBitmap(Bitmap.createScaledBitmap(src, nw, nh, true), padX, padY, null);

        ByteBuffer input = ByteBuffer.allocateDirect(128 * 128 * 3 * 4).order(ByteOrder.nativeOrder());
        int[] px = new int[128 * 128];
        canvasBmp.getPixels(px, 0, 128, 0, 0, 128, 128);
        for (int p : px) {
            input.putFloat(((p >> 16) & 0xFF) / 127.5f - 1f);
            input.putFloat(((p >> 8) & 0xFF) / 127.5f - 1f);
            input.putFloat((p & 0xFF) / 127.5f - 1f);
        }
        input.rewind();
        float[][][] regressors = new float[1][896][16];
        float[][][] classificators = new float[1][896][1];
        Object[] inputs = {input};
        java.util.Map<Integer, Object> outputs = new java.util.HashMap<>();
        // Output order in the model: regressors, classificators.
        outputs.put(0, regressors);
        outputs.put(1, classificators);
        detector.runForMultipleInputsOutputs(inputs, outputs);

        List<Face> cand = new ArrayList<>();
        for (int i = 0; i < 896; i++) {
            double logit = Math.max(-100, Math.min(100, classificators[0][i][0]));
            double score = 1.0 / (1.0 + Math.exp(-logit));
            if (score < 0.5) continue;
            float cx = anchors[i][0] + regressors[0][i][0] / 128f;
            float cy = anchors[i][1] + regressors[0][i][1] / 128f;
            float bw = regressors[0][i][2] / 128f;
            float bh = regressors[0][i][3] / 128f;
            float pxCx = (cx * 128 - padX) / s;
            float pxCy = (cy * 128 - padY) / s;
            float pxW = bw * 128 / s;
            float pxH = bh * 128 / s;
            Face f = new Face();
            f.score = (float) score;
            f.box = new RectF(pxCx - pxW / 2, pxCy - pxH / 2, pxCx + pxW / 2, pxCy + pxH / 2);
            f.keypoints = new float[6][2];
            for (int k = 0; k < 6; k++) {
                float kx = anchors[i][0] + regressors[0][i][4 + 2 * k] / 128f;
                float ky = anchors[i][1] + regressors[0][i][5 + 2 * k] / 128f;
                f.keypoints[k][0] = (kx * 128 - padX) / s;
                f.keypoints[k][1] = (ky * 128 - padY) / s;
            }
            cand.add(f);
        }
        Collections.sort(cand, (a, b) -> Float.compare(b.score, a.score));
        List<Face> keep = new ArrayList<>();
        for (Face c : cand) {
            boolean ok = true;
            for (Face k : keep) {
                float ix = Math.max(0, Math.min(c.box.right, k.box.right) - Math.max(c.box.left, k.box.left));
                float iy = Math.max(0, Math.min(c.box.bottom, k.box.bottom) - Math.max(c.box.top, k.box.top));
                float inter = ix * iy;
                float union = c.box.width() * c.box.height() + k.box.width() * k.box.height() - inter;
                if (union > 0 && inter / union > 0.3f) { ok = false; break; }
            }
            if (ok) keep.add(c);
        }
        Collections.sort(keep, (a, b) -> Float.compare(
                b.box.width() * b.box.height(), a.box.width() * a.box.height()));
        return keep;
    }

    /** Similarity-align eyes+nose to the ArcFace 112x112 template. */
    private Bitmap alignedCrop(Bitmap src, Face face) {
        float[] eyeA = face.keypoints[0], eyeB = face.keypoints[1], nose = face.keypoints[2];
        float[] leftEye = eyeA[0] <= eyeB[0] ? eyeA : eyeB;
        float[] rightEye = eyeA[0] <= eyeB[0] ? eyeB : eyeA;
        // Least-squares similarity transform (rotation+uniform scale+
        // translation) via complex arithmetic: dst = a*src + b.
        double[][] srcPts = {{leftEye[0], leftEye[1]}, {rightEye[0], rightEye[1]}, {nose[0], nose[1]}};
        double[][] dstPts = {{38.2946, 51.6963}, {73.5318, 51.5014}, {56.0252, 71.7366}};
        double msx = 0, msy = 0, mdx = 0, mdy = 0;
        for (int i = 0; i < 3; i++) {
            msx += srcPts[i][0]; msy += srcPts[i][1];
            mdx += dstPts[i][0]; mdy += dstPts[i][1];
        }
        msx /= 3; msy /= 3; mdx /= 3; mdy /= 3;
        double numRe = 0, numIm = 0, den = 0;
        for (int i = 0; i < 3; i++) {
            double sx = srcPts[i][0] - msx, sy = srcPts[i][1] - msy;
            double dx = dstPts[i][0] - mdx, dy = dstPts[i][1] - mdy;
            numRe += dx * sx + dy * sy;
            numIm += dy * sx - dx * sy;
            den += sx * sx + sy * sy;
        }
        double aRe = numRe / den, aIm = numIm / den;
        double bRe = mdx - (aRe * msx - aIm * msy);
        double bIm = mdy - (aIm * msx + aRe * msy);
        Matrix m = new Matrix();
        m.setValues(new float[]{(float) aRe, (float) -aIm, (float) bRe,
                (float) aIm, (float) aRe, (float) bIm, 0, 0, 1});
        Bitmap out = Bitmap.createBitmap(112, 112, Bitmap.Config.ARGB_8888);
        Canvas canvas = new Canvas(out);
        canvas.drawColor(Color.BLACK);
        canvas.drawBitmap(src, m, new android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG));
        return out;
    }

    /** MobileFaceNet embedding. Inputs are NCHW float in [0,1], matching
     *  the model metadata; thresholds are calibrated for this scaling. */
    public synchronized float[] embed(Bitmap crop112) {
        ByteBuffer input = ByteBuffer.allocateDirect(3 * 112 * 112 * 4).order(ByteOrder.nativeOrder());
        int[] px = new int[112 * 112];
        crop112.getPixels(px, 0, 112, 0, 0, 112, 112);
        for (int ch = 0; ch < 3; ch++) {
            int shift = 16 - 8 * ch;
            for (int p : px) {
                input.putFloat(((p >> shift) & 0xFF) / 255f);
            }
        }
        input.rewind();
        ByteBuffer input2 = ByteBuffer.allocateDirect(3 * 112 * 112 * 4).order(ByteOrder.nativeOrder());
        input2.put(input.duplicate());
        input2.rewind();
        input.rewind();
        float[][] out = new float[2][128];
        Object[] inputs = {input, input2};
        java.util.Map<Integer, Object> outputs = new java.util.HashMap<>();
        outputs.put(0, out);
        recognizer.runForMultipleInputsOutputs(inputs, outputs);
        float[] emb = out[0];
        double norm = 0;
        for (float v : emb) norm += v * v;
        norm = Math.sqrt(norm);
        if (norm > 0) for (int i = 0; i < emb.length; i++) emb[i] /= norm;
        return emb;
    }

    public static float cosine(float[] a, float[] b) {
        double dot = 0;
        for (int i = 0; i < a.length; i++) dot += a[i] * b[i];
        return (float) dot;
    }
}
