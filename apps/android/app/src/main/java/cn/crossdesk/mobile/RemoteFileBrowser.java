package cn.crossdesk.mobile;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.nio.charset.StandardCharsets;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/** Speaks the desktop host's file_browser control-stream protocol (download from PC). */
final class RemoteFileBrowser {
    interface Page { void done(JSONArray entries, String next, String parent, String path, String error); }
    interface Status { void update(String text); }

    private final NativeSession session;
    private int nextId = 0;
    private final Map<Integer, Page> pending = new HashMap<>();
    Status status;

    /** Per-file download progress, mirroring the iOS downloadLog list. */
    static final class LogItem {
        final String name;
        double progress;
        String status;
        LogItem(String name, double progress, String status) { this.name = name; this.progress = progress; this.status = status; }
    }
    private final List<LogItem> downloadLog = new java.util.ArrayList<>();
    /** UI change hook; invoked on the UI thread by updateDownloadLog callers. */
    Runnable logChanged;
    List<LogItem> downloadLog() { return downloadLog; }
    void updateDownloadLog(String name, double progress, String status) {
        if (name == null || name.isEmpty()) return;
        for (LogItem item : downloadLog) {
            if (item.name.equals(name)) {
                item.progress = progress; item.status = status;
                if (logChanged != null) logChanged.run();
                return;
            }
        }
        downloadLog.add(new LogItem(name, progress, status));
        if (logChanged != null) logChanged.run();
    }

    RemoteFileBrowser(NativeSession session) { this.session = session; }

    private int allocate() { nextId++; if (nextId <= 0) nextId = 1; return nextId; }

    void listPage(String path, String cursor, Page page) {
        int id = allocate();
        pending.put(id, page);
        try {
            JSONObject m = new JSONObject();
            m.put("type", "file_browser");
            m.put("version", 1);
            m.put("op", "list");
            m.put("id", id);
            m.put("path", path);
            m.put("pagination", 1);
            if (cursor != null && !cursor.isEmpty()) m.put("cursor", cursor);
            session.fileBrowserRequest(m.toString().getBytes(StandardCharsets.UTF_8));
        } catch (JSONException e) {
            pending.remove(id);
            page.done(new JSONArray(), "", "", path, "malformed");
        }
    }

    void download(List<String> paths) {
        if (paths == null || paths.isEmpty()) return;
        int id = allocate();
        try {
            JSONObject m = new JSONObject();
            m.put("type", "file_browser");
            m.put("version", 1);
            m.put("op", "copy");
            m.put("id", id);
            m.put("paths", new JSONArray(paths));
            m.put("destination", "D:\\Data");
            m.put("transfer_id", UUID.randomUUID().toString());
            m.put("file_results", true);
            session.fileBrowserRequest(m.toString().getBytes(StandardCharsets.UTF_8));
            if (status != null) status.update("正在下载 " + paths.size() + " 个文件…");
        } catch (JSONException e) {
            if (status != null) status.update("下载请求失败");
        }
    }

    void handle(byte[] data) {
        try {
            JSONObject o = new JSONObject(new String(data, StandardCharsets.UTF_8));
            String op = o.optString("op", "");
            if ("reply".equals(op)) {
                int id = o.optInt("id", 0);
                Page p = pending.remove(id);
                if (p == null) return;
                if (!o.optBoolean("ok", false)) {
                    p.done(new JSONArray(), "", "", o.optString("path", ""), o.optString("error", "list_failed"));
                } else {
                    p.done(o.optJSONArray("entries") != null ? o.optJSONArray("entries") : new JSONArray(),
                            o.optString("next", ""), o.optString("parent", ""),
                            o.optString("path", ""), null);
                }
            } else if ("prepare".equals(op)) {
                reply(o.optInt("id", 0));
            } else if ("notice".equals(op)) {
                if ("queued".equals(o.optString("message", ""))) {
                    if (status != null) status.update("已加入下载队列");
                } else if (!o.optBoolean("ok", true)) {
                    if (status != null) status.update("下载失败");
                }
            }
        } catch (JSONException ignored) {
        }
    }

    private void reply(int id) {
        try {
            JSONObject m = new JSONObject();
            m.put("type", "file_browser");
            m.put("version", 1);
            m.put("op", "reply");
            m.put("id", id);
            m.put("ok", true);
            session.fileBrowserRequest(m.toString().getBytes(StandardCharsets.UTF_8));
        } catch (JSONException ignored) {
        }
    }

    static String join(String base, String name) {
        if (base == null || base.isEmpty()) return name;
        boolean windows = base.contains("\\") || base.matches("^[A-Za-z]:.*");
        if (base.endsWith("\\") || base.endsWith("/")) return base + name;
        return base + (windows ? "\\" : "/") + name;
    }

    static String displayName(String path) {
        if (path == null || "@roots".equals(path)) return "选择要下载的文件";
        String trimmed = (path.endsWith("\\") || path.endsWith("/")) ? path.substring(0, path.length() - 1) : path;
        if (trimmed.length() == 2 && trimmed.endsWith(":")) {
            String letter = trimmed.substring(0, 1).toUpperCase();
            if ("C".equals(letter)) return "OS (C:)";
            if ("D".equals(letter)) return "DATA (D:)";
            return "磁盘 (" + letter + ":)";
        }
        String[] parts = trimmed.split("[\\\\/]");
        return parts.length > 0 ? parts[parts.length - 1] : path;
    }
}
