package com.salman.attendance;

import android.content.Context;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;

/** App-private local storage only. allowBackup=false in the manifest, so
 *  face embeddings never leave the phone through Android backup either. */
public class Store {

    public static class Student {
        public String name;
        public List<float[]> embeddings = new ArrayList<>();
    }

    private final File file;
    public final List<Student> students = new ArrayList<>();

    public Store(Context ctx) {
        file = new File(ctx.getFilesDir(), "students.json");
        load();
    }

    private void load() {
        try {
            if (!file.exists()) return;
            byte[] data = new byte[(int) file.length()];
            try (FileInputStream in = new FileInputStream(file)) {
                int off = 0;
                while (off < data.length) {
                    int r = in.read(data, off, data.length - off);
                    if (r < 0) break;
                    off += r;
                }
            }
            JSONArray arr = new JSONArray(new String(data, StandardCharsets.UTF_8));
            for (int i = 0; i < arr.length(); i++) {
                JSONObject o = arr.getJSONObject(i);
                Student st = new Student();
                st.name = o.getString("name");
                JSONArray embs = o.getJSONArray("embeddings");
                for (int j = 0; j < embs.length(); j++) {
                    JSONArray e = embs.getJSONArray(j);
                    float[] v = new float[e.length()];
                    for (int k = 0; k < e.length(); k++) v[k] = (float) e.getDouble(k);
                    st.embeddings.add(v);
                }
                students.add(st);
            }
        } catch (Exception ignored) {
        }
    }

    public void save() {
        try {
            JSONArray arr = new JSONArray();
            for (Student st : students) {
                JSONObject o = new JSONObject();
                o.put("name", st.name);
                JSONArray embs = new JSONArray();
                for (float[] v : st.embeddings) {
                    JSONArray e = new JSONArray();
                    for (float x : v) e.put(x);
                    embs.put(e);
                }
                o.put("embeddings", embs);
                arr.put(o);
            }
            try (FileOutputStream out = new FileOutputStream(file)) {
                out.write(arr.toString().getBytes(StandardCharsets.UTF_8));
            }
        } catch (Exception ignored) {
        }
    }

    public Student findOrCreate(String name) {
        for (Student st : students) if (st.name.equals(name)) return st;
        Student st = new Student();
        st.name = name;
        students.add(st);
        return st;
    }
}
