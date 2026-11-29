"""Optional local desktop operator window; never exposes an HTTP write API."""
from pathlib import Path

from javconnect.collections import CollectionService, parse_collection, MAX_FILE
from javconnect.sdk import StoragePolicy
from javconnect.exporting import FORMATS, TEMPLATES, select_records, render, write_new
from javconnect.local_tasks import run_snapshot


class DesktopController:
    def __init__(self, engine, owner="local-operator"):
        self.engine, self.owner = engine, owner
        self.library = CollectionService(engine, owner)

    def read_file(self, path):
        with Path(path).open("rb") as stream:
            return parse_collection(stream.read(MAX_FILE + 1))

    def import_file(self, path, *, save=False):
        return self.library.import_snapshot(self.read_file(path), policy=(
            StoragePolicy.SAVE if save else StoragePolicy.PREVIEW))

    def export_bytes(self, ids, fmt, template, font=None):
        rows = select_records(self.engine, self.owner, ids=ids)
        return render(rows, fmt, template=template, font_path=font)

    def sync(self, path, *, stage=False, receipt_dir=None, expected_digest=None):
        return run_snapshot(self.engine, self.owner, path, stage=stage, receipt_dir=receipt_dir,
                            expected_digest=expected_digest)


def launch(engine):
    # Tk is optional and requires a graphical desktop. No network listener.
    import tkinter as tk
    from tkinter import ttk, filedialog, messagebox, simpledialog
    ctl = DesktopController(engine)
    try:
        root = tk.Tk()
    except tk.TclError:
        raise ValueError("Desktop graphical display unavailable") from None
    root.title("JavConnect · 本机私人资料库")
    root.geometry("920x660")
    root.minsize(650, 450)
    root.columnconfigure(0, weight=1)
    root.rowconfigure(2, weight=1)
    ttk.Label(root, text="私人资料库 · 本机操作 · 不连接外部服务",
              font=("TkDefaultFont", 15, "bold")).grid(row=0, column=0, sticky="w", padx=16, pady=12)
    filters = ttk.Frame(root, padding=8)
    filters.grid(row=1, column=0, sticky="ew")
    query, status, favorite = tk.StringVar(), tk.StringVar(), tk.BooleanVar()
    ttk.Entry(filters, textvariable=query, width=24).pack(side="left", padx=4)
    ttk.Combobox(filters, textvariable=status, state="readonly", width=14,
                 values=("", "planned", "in_progress", "completed", "archived")).pack(side="left", padx=4)
    ttk.Checkbutton(filters, text="仅收藏", variable=favorite).pack(side="left")
    tree = ttk.Treeview(root, columns=("title", "source", "state", "fav"), show="headings", selectmode="extended")
    for key, title, width in (("title", "名称", 360), ("source", "来源", 140),
                              ("state", "状态", 120), ("fav", "收藏", 60)):
        tree.heading(key, text=title)
        tree.column(key, width=width, stretch=key == "title")
    tree.grid(row=2, column=0, sticky="nsew", padx=16)
    scrollbar = ttk.Scrollbar(root, orient="vertical", command=tree.yview)
    scrollbar.grid(row=2, column=1, sticky="ns")
    tree.configure(yscrollcommand=scrollbar.set)
    notice = tk.StringVar()
    offset = 0
    current = {}
    def refresh():
        nonlocal current
        rows = ctl.library.library(query=query.get(), status=status.get() or None,
                                   favorite_only=favorite.get(), limit=101, offset=offset)
        current = {row["id"]: row for row in rows[:100]}
        tree.delete(*tree.get_children())
        for uid, row in current.items():
            tree.insert("", "end", iid=uid, values=(row["title"], row["source"],
                        row["status"] or "", "✓" if row["favorite"] else ""))
        notice.set(f"第 {offset + 1 if current else offset}–{offset + len(current)} 条")
        next_btn.configure(state="normal" if len(rows) > 100 else "disabled")
        prev_btn.configure(state="normal" if offset else "disabled")
    def guard(fn):
        def call():
            try:
                fn()
            except Exception:
                messagebox.showerror("操作未完成", "请检查资料选择、文件、权限或数据库状态。", parent=root)
        return call
    def search():
        nonlocal offset
        offset = 0
        refresh()
    def page(delta):
        nonlocal offset
        offset = max(0, offset + delta)
        refresh()
    def one():
        ids = tree.selection()
        if len(ids) != 1:
            raise ValueError("Select one record")
        return ids[0]
    def note():
        uid = one()
        old = ctl.library.note(uid)
        dialog = tk.Toplevel(root)
        dialog.title("私人笔记")
        dialog.transient(root)
        dialog.grab_set()
        editor = tk.Text(dialog, width=65, height=14, wrap="word")
        editor.pack(fill="both", expand=True, padx=12, pady=12)
        editor.insert("1.0", old)
        def save_note():
            if ctl.library.note(uid) != old:
                messagebox.showwarning("笔记已改变", "请关闭并重新打开，避免覆盖其他编辑。", parent=dialog)
                return
            ctl.library.set_note(uid, editor.get("1.0", "end-1c"), expected=old)
            dialog.destroy()
        ttk.Button(dialog, text="保存笔记", command=guard(save_note)).pack(pady=8)
    def toggle():
        uid = one()
        ctl.library.favorite(uid, enabled=not current[uid]["favorite"])
        refresh()
    def set_status():
        uid = one()
        value = simpledialog.askstring("状态", "planned / in_progress / completed / archived", parent=root)
        if value is not None:
            ctl.library.set_status(uid, value)
            refresh()
    def collection():
        uid = one()
        name = simpledialog.askstring("加入清单", "输入已有或新清单名称", parent=root)
        if name:
            if messagebox.askyesno("确认", "创建或使用此清单并加入选中资料？", parent=root):
                cid = ctl.library.create(name)
                ctl.library.add(cid, uid)
                refresh()
    def import_file():
        path = filedialog.askopenfilename(filetypes=[("JSON", "*.json")], parent=root)
        if path:
            snapshot = ctl.read_file(path)
            preview = ctl.library.preview(snapshot)
            if messagebox.askyesno("导入预览", f"清单：{preview['name']}\n资料：{len(preview['records'])} 条\n确认保存全部？", parent=root):
                ctl.library.import_snapshot(snapshot, policy=StoragePolicy.SAVE)
                search()
    def sync():
        path = filedialog.askopenfilename(filetypes=[("JSON", "*.json")], parent=root)
        if not path:
            return
        result = ctl.sync(path)
        if messagebox.askyesno("同步预览", f"候选变更：{len(result['changes'])} 项。\n生成待审核记录？不会自动应用。", parent=root):
            dest = filedialog.askdirectory(title="选择已有私有运行记录目录", parent=root)
            if dest:
                result = ctl.sync(path, stage=True, receipt_dir=dest, expected_digest=result['sha256'])
                messagebox.showinfo("待审核", f"任务 ID：{result['run_id']}\n请使用 CLI sync-history / sync-resolve 审核。", parent=root)
    def export():
        ids = tree.selection()
        if not ids:
            raise ValueError("Select records")
        fmt = simpledialog.askstring("导出格式", "md / json / csv / pdf", initialvalue="md", parent=root)
        if fmt is None:
            return
        if fmt not in FORMATS:
            raise ValueError("Unknown format")
        template = simpledialog.askstring("模板", "compact / reference / detailed", initialvalue="detailed", parent=root)
        if template is None:
            return
        if template not in TEMPLATES:
            raise ValueError("Unknown template")
        font = None
        if fmt == "pdf" and messagebox.askyesno("字体", "使用本机 TrueType 字体？中文需要合适字体。", parent=root):
            font = filedialog.askopenfilename(filetypes=[("TrueType", "*.ttf")], parent=root)
            if not font:
                return
        data = ctl.export_bytes(list(ids), fmt, template, font)
        if not messagebox.askyesno("导出预览", f"{len(ids)} 条 · {len(data)} 字节\n确认选择输出位置？不覆盖旧文件。", parent=root):
            return
        dest = filedialog.asksaveasfilename(defaultextension="." + fmt, filetypes=[(fmt, "*." + fmt)], parent=root)
        if dest:
            write_new(dest, data, fmt)
            messagebox.showinfo("导出完成", "已创建新文件。", parent=root)
    def notion():
        import os
        from javconnect.accounts import AccountService, key_file
        from javconnect.notion_sync import login, plan, list_pages, refresh_grant
        from javconnect.notion_ledger import DeliveryLedger
        location = os.getenv("JAVCONNECT_VAULT_KEY_FILE", "")
        service = AccountService(ctl.engine, key_file(Path(location)))
        accounts = [a for a in service.list(ctl.owner) if a["provider"] == "notion" and a["status"] == "stored"]
        if not accounts or messagebox.askyesno("Notion", "重新授权 Notion 账号？选择否使用已有账号。", parent=root):
            if not messagebox.askyesno("授权", "打开官方 Notion 登录页面并加密保存授权？", parent=root):
                return
            grant = login(os.environ.get("JAVCONNECT_NOTION_CLIENT_ID", ""), os.environ.get("JAVCONNECT_NOTION_CLIENT_SECRET", ""))
            account_id = service.connect(ctl.owner, grant)
        else:
            account_id = simpledialog.askstring("授权账号", "请选择本机授权 ID：\n" + "\n".join(a["id"] for a in accounts), initialvalue=accounts[0]["id"], parent=root)
            if account_id is None:
                return
        if messagebox.askyesno("Notion", "是否刷新现有授权令牌？", parent=root):
            service.renew(ctl.owner, account_id, lambda grant: refresh_grant(grant,
                os.environ.get("JAVCONNECT_NOTION_CLIENT_ID", ""), os.environ.get("JAVCONNECT_NOTION_CLIENT_SECRET", "")))
        ids = list(tree.selection())
        if not ids:
            messagebox.showinfo("Notion", "授权已保存。请选择资料后再次打开 Notion。", parent=root)
            return
        query = simpledialog.askstring("Notion", "搜索已授权页面标题（留空列出第一页）", parent=root)
        if query is None:
            return
        grant = service.grant(ctl.owner, account_id)
        cursor = None
        while True:
            result = list_pages(grant, query, cursor)
            pages = result["pages"]
            options = "\n".join(f"{i+1}. {p['title'][:70]}" for i, p in enumerate(pages))
            if result["next_cursor"]:
                options += "\n0. 下一页"
            if not pages and not result["next_cursor"]:
                messagebox.showinfo("Notion", "未找到可选授权页面，请检查授权范围。", parent=root)
                return
            choice = simpledialog.askinteger("选择授权页面", options, minvalue=0 if result["next_cursor"] else 1, maxvalue=len(pages), parent=root)
            if choice is None:
                return
            if choice == 0:
                cursor = result["next_cursor"]
                continue
            parent = pages[choice-1]["id"]
            break
        rows = select_records(ctl.engine, ctl.owner, ids=ids)
        payload = plan(rows, parent)
        if messagebox.askyesno("同步确认", f"将 {len(rows)} 条资料直接写入所选 Notion 页面？不修改已有页面。", parent=root):
            result = DeliveryLedger(ctl.engine, ctl.owner).send(service, account_id, ids, parent)
            messagebox.showinfo("Notion", f"状态：{result['status']}\n同步记录：{result['id']}\n页面 ID：{result['page_id'] or '待核对'}", parent=root)
    def knowledge():
        from javconnect.knowledge import deliver, TARGETS
        ids = list(tree.selection())
        if not ids:
            raise ValueError("Select records")
        target = "obsidian"
        dest = filedialog.askdirectory(title="选择已存在的本地输出目录", parent=root)
        if not dest:
            return
        template = simpledialog.askstring("模板", "compact / reference / detailed", initialvalue="detailed", parent=root)
        if template is None:
            return
        rows = select_records(ctl.engine, ctl.owner, ids=ids)
        preview = deliver(rows, target, dest, template=template)
        conflict_copy = False
        if target == "obsidian" and preview["counts"]["conflict"]:
            conflict_copy = messagebox.askyesno("文件冲突", "是否为冲突资料生成独立版本副本？原有笔记不修改。", parent=root)
            if conflict_copy:
                preview = deliver(rows, target, dest, template=template, conflict_copy=True)
        counts = preview["counts"]
        if messagebox.askyesno("写入确认", f"新文件 {counts['new']} · 相同 {counts['unchanged']} · 冲突 {counts['conflict']}\n仅新建文件，保留所有已有笔记。目录如已开启云同步，文件可能由该软件上传。继续？", parent=root):
            result = deliver(rows, target, dest, template=template, write=True, conflict_copy=conflict_copy)["counts"]
            messagebox.showinfo("交付结果", f"新建 {result['created']} · 跳过 {result['unchanged']} · 冲突 {result['conflict']} · 失败 {result['failed']}", parent=root)
    ttk.Button(filters, text="搜索", command=guard(search)).pack(side="left", padx=4)
    nav = ttk.Frame(root, padding=8)
    nav.grid(row=3, column=0, sticky="ew")
    prev_btn = ttk.Button(nav, text="上一页", command=guard(lambda: page(-100)))
    next_btn = ttk.Button(nav, text="下一页", command=guard(lambda: page(100)))
    prev_btn.pack(side="left")
    next_btn.pack(side="left")
    ttk.Label(nav, textvariable=notice).pack(side="left", padx=8)
    actions = ttk.Frame(root, padding=8)
    actions.grid(row=4, column=0, sticky="ew")
    for label, fn in (("导入", import_file), ("收藏", toggle), ("状态", set_status),
                      ("笔记", note), ("加入清单", collection), ("同步", sync), ("导出", export), ("Obsidian", knowledge), ("Notion", notion)):
        ttk.Button(actions, text=label, command=guard(fn)).pack(side="left", padx=2)
    guard(refresh)()
    root.mainloop()
