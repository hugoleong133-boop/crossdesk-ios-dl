package cn.crossdesk.mobile;

import android.content.Context;
import android.view.Gravity;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.Collections;

/** Simple directory browser for downloading files from the controlled computer. */
final class FileBrowserView extends LinearLayout {
    interface Close { void close(); }

    private final MobileUi ui;
    private final RemoteFileBrowser browser;
    private final Close close;
    private final TextView title;
    private final TextView status;
    private final LinearLayout history;
    private final LinearLayout list;
    private String path = "@roots";
    private String parent = "";

    FileBrowserView(Context context, MobileUi ui, RemoteFileBrowser browser, Close close) {
        super(context);
        this.ui = ui;
        this.browser = browser;
        this.close = close;
        setOrientation(VERTICAL);
        setPadding(ui.dp(12), ui.dp(12), ui.dp(12), ui.dp(12));

        LinearLayout header = new LinearLayout(context);
        header.setGravity(Gravity.CENTER_VERTICAL);
        TextView back = ui.action("返回", MobileUi.BLUE, () -> {
            if ("@roots".equals(path)) close.close(); else load(parent);
        });
        header.addView(back);
        header.addView(ui.action("磁盘", MobileUi.BLUE, () -> load("@roots")));
        title = ui.text("", 16, true);
        header.addView(title, new LinearLayout.LayoutParams(0, -2, 1));
        addView(header);

        status = ui.text("", 12, false);
        addView(status);
        browser.status = status::setText;

        // Per-file download progress list (mirrors the iOS downloadLog row).
        history = new LinearLayout(context);
        history.setOrientation(VERTICAL);
        addView(history);
        browser.logChanged = this::renderDownloadLog;

        ScrollView scroll = new ScrollView(context);
        list = new LinearLayout(context);
        list.setOrientation(VERTICAL);
        scroll.addView(list);
        addView(scroll, new LinearLayout.LayoutParams(-1, 0, 1));

        load("D:\\Data");
    }

    private void renderDownloadLog() {
        if (history == null) return;
        history.removeAllViews();
        java.util.List<RemoteFileBrowser.LogItem> log = browser.downloadLog();
        if (log.isEmpty()) return;
        for (RemoteFileBrowser.LogItem item : log) {
            LinearLayout line = new LinearLayout(getContext());
            line.setOrientation(HORIZONTAL);
            line.setGravity(Gravity.CENTER_VERTICAL);
            line.setPadding(0, ui.dp(4), 0, ui.dp(4));
            TextView name = ui.text(item.name, 13, false);
            name.setSingleLine(true);
            name.setEllipsize(android.text.TextUtils.TruncateAt.MIDDLE);
            line.addView(name, new LinearLayout.LayoutParams(0, -2, 1));
            TextView state = ui.text(item.status, 12, true);
            state.setSingleLine(true);
            state.setTextColor("失败".equals(item.status) ? MobileUi.RED
                    : "已完成".equals(item.status) ? MobileUi.GREEN : MobileUi.SECONDARY);
            LinearLayout.LayoutParams sp = ui.size(-2, -2);
            sp.leftMargin = ui.dp(8);
            line.addView(state, sp);
            history.addView(line);
        }
    }

    private void load(String target) {
        status.setText("读取中…");
        browser.listPage(target, "", (entries, next, par, resolved, error) -> {
            if (error != null) {
                if (target.contains("\\") && !target.contains("/")) { load(target.replace("\\", "/")); return; }
                if (!"@roots".equals(target)) { load("@roots"); return; }
                status.setText("读取失败：" + error); return;
            }
            path = (resolved == null || resolved.isEmpty()) ? target : resolved;
            parent = par;
            title.setText(RemoteFileBrowser.displayName(path));
            status.setText("");
            list.removeAllViews();
            for (int i = 0; i < entries.length(); i++) {
                JSONObject entry = entries.optJSONObject(i);
                if (entry == null) continue;
                String name = entry.optString("name", "");
                boolean directory = entry.optBoolean("directory", false);
                String full = entry.optString("path", "");
                if (full.isEmpty()) full = RemoteFileBrowser.join(path, name);
                final String fullPath = full;
                TextView row = ui.text((directory ? "📁 " : "📄 ") + name +
                        (directory ? "" : "   " + size(entry.optLong("size", 0))), 15, false);
                row.setPadding(0, ui.dp(10), 0, ui.dp(10));
                row.setOnClickListener(v -> { if (directory) load(fullPath); });
                list.addView(row);
                if (!directory) {
                    list.addView(ui.action("下载", MobileUi.BLUE,
                            () -> browser.download(Collections.singletonList(fullPath))));
                }
            }
            if (entries.length() == 0) list.addView(ui.text("空目录", 13, false));
        });
    }

    private static String size(long n) {
        if (n < 1024) return n + " B";
        if (n < 1048576) return String.format(java.util.Locale.US, "%.1f KB", n / 1024.0);
        if (n < 1073741824L) return String.format(java.util.Locale.US, "%.1f MB", n / 1048576.0);
        return String.format(java.util.Locale.US, "%.1f GB", n / 1073741824.0);
    }
}
