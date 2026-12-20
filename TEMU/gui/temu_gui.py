#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""TEMU 图形界面前端（数字逻辑与计算机系统 实验三 GUI 加分项）

通过标准输入/输出管道驱动命令行版 TEMU（build/temu），提供：
  - 寄存器面板（info r）
  - 单步 si / 执行 N 条 / 继续 c / 重启
  - 监视点：添加 w EXPR、删除 d N、查看 info w
  - 内存扫描 x N EXPR、表达式求值 p EXPR
  - 运行日志（反汇编、监视点触发信息）

用法（先 make 出 build/temu 以及 inst.bin/data.bin）：
    python3 gui/temu_gui.py                  # 默认程序 logic，自动找 ./build/temu
    python3 gui/temu_gui.py instr_b          # 指定测试程序名（读当前目录的 inst.bin / data.bin）
    python3 gui/temu_gui.py logic --temu ./build/temu
    python3 gui/temu_gui.py --cmd "wsl.exe -- bash -lc 'cd /mnt/d/.../TEMU && stdbuf -o0 ./build/temu logic'"

说明：
  - Linux 下运行 GUI 需要 python3-tk（sudo apt install python3-tk）。
  - Windows 下脚本会自动通过 wsl.exe 调用 WSL 里的 TEMU（temu 为 Linux 可执行文件），
    用 WSL 的 stdbuf -o0 关闭 C 标准输出缓冲，保证提示符能即时读到。
"""

import argparse
import os
import re
import subprocess
import sys
import threading
import time

PROMPT = "(temu) "
DEFAULT_TIMEOUT = 10.0


# --------------------------------------------------------------------------
# TEMU 进程会话（与界面无关，可单独测试）
# --------------------------------------------------------------------------
class TemuSession:
    """启动一个 TEMU 进程并通过管道收发控制台命令。"""

    def __init__(self, cmd, cwd=None):
        env = os.environ.copy()
        env["WSL_UTF8"] = "1"  # WSL 提示信息按 UTF-8 输出，避免乱码
        self.proc = subprocess.Popen(
            cmd,
            cwd=cwd,
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            env=env,
            bufsize=0,
        )
        self._buf = ""
        self._eof = False
        self._lock = threading.Lock()
        self._cond = threading.Condition(self._lock)
        self._reader = threading.Thread(target=self._read_loop, daemon=True)
        self._reader.start()

    # ---- 后台读线程 ----
    def _read_loop(self):
        fd = self.proc.stdout.fileno()
        while True:
            try:
                chunk = os.read(fd, 4096)
            except OSError:
                chunk = b""
            if not chunk:
                with self._cond:
                    self._eof = True
                    self._cond.notify_all()
                return
            text = chunk.decode("utf-8", "replace").replace("\r\n", "\n").replace("\r", "\n")
            with self._cond:
                self._buf += text
                self._cond.notify_all()

    # ---- 等待并取出提示符之前的一段输出 ----
    def wait_prompt(self, timeout=DEFAULT_TIMEOUT):
        deadline = time.time() + timeout
        with self._cond:
            while True:
                if PROMPT in self._buf:
                    idx = self._buf.rfind(PROMPT)
                    out = self._buf[:idx]
                    self._buf = self._buf[idx + len(PROMPT):]
                    return out
                if self._eof:
                    out = self._buf
                    self._buf = ""
                    return out
                remaining = deadline - time.time()
                if remaining <= 0:
                    raise TimeoutError("等待 TEMU 输出超时（可能仍在运行）")
                self._cond.wait(min(remaining, 0.2))

    def start(self, timeout=DEFAULT_TIMEOUT):
        """等待 TEMU 启动后的第一条提示符，返回欢迎信息。"""
        return self.wait_prompt(timeout)

    def send(self, cmd, timeout=DEFAULT_TIMEOUT):
        """发送一条命令，返回该命令执行到下一个提示符之间的输出。"""
        if self._eof:
            raise RuntimeError("TEMU 进程已退出")
        data = (cmd + "\n").encode("utf-8")
        self.proc.stdin.write(data)
        self.proc.stdin.flush()
        return self.wait_prompt(timeout)

    def close(self):
        try:
            if self.proc.poll() is None:
                try:
                    self.proc.stdin.write(b"q\n")
                    self.proc.stdin.flush()
                    self.proc.wait(timeout=1.5)
                except Exception:
                    pass
                if self.proc.poll() is None:
                    self.proc.kill()
        except Exception:
            pass
        try:
            if self.proc.stdin:
                self.proc.stdin.close()
        except Exception:
            pass
        try:
            if self.proc.stdout:
                self.proc.stdout.close()
        except Exception:
            pass


# --------------------------------------------------------------------------
# 输出解析
# --------------------------------------------------------------------------
REG_RE = re.compile(r"^\s*(\S+)\s+0x([0-9a-fA-F]{8})\s+(-?\d+)\s*$")
WP_RE = re.compile(r"^\s*(\d+)\s+0x([0-9a-fA-F]{8})\s+(.+?)\s*$")


def parse_registers(text):
    """解析 display_reg() 的输出，返回 [(name, hex8, dec), ...]"""
    rows = []
    for line in text.splitlines():
        m = REG_RE.match(line)
        if m:
            rows.append((m.group(1), m.group(2).lower(), m.group(3)))
    return rows


def parse_watchpoints(text):
    """解析 wp_print()/info w 的输出，返回 [(no, value_hex8, expr), ...]"""
    rows = []
    for line in text.splitlines():
        m = WP_RE.match(line)
        if m:
            rows.append((m.group(1), m.group(2).lower(), m.group(3)))
    return rows


def strip_ansi(text):
    return re.sub(r"\x1b\[[0-9;]*m", "", text)


# --------------------------------------------------------------------------
# 启动命令构造
# --------------------------------------------------------------------------
def build_default_cmd(script_path, program, temu_bin=None):
    """返回 (cmd_list, cwd)。Windows 下自动通过 wsl.exe 在 WSL 中运行 TEMU。"""
    temu_dir = os.path.dirname(os.path.dirname(os.path.abspath(script_path)))  # TEMU/

    if temu_bin:
        return [temu_bin, program], temu_dir

    if os.name == "nt":
        try:
            win_path = temu_dir.replace("\\", "/")
            linux_dir = subprocess.check_output(
                ["wsl.exe", "wslpath", "-a", win_path],
                text=True, encoding="utf-8", errors="replace",
                stderr=subprocess.DEVNULL,
            ).strip()
        except Exception:
            linux_dir = None
        if linux_dir:
            shell_cmd = "cd '%s' && exec stdbuf -o0 -e0 ./build/temu '%s'" % (
                linux_dir.replace("'", "'\"'\"'"), program.replace("'", "'\"'\"'"))
            return ["wsl.exe", "--", "bash", "-lc", shell_cmd], None
        # 兜底：直接在 Windows 上找 build/temu.exe
        return [os.path.join(temu_dir, "build", "temu.exe"), program], temu_dir

    # Linux / macOS
    return ["stdbuf", "-o0", "-e0", os.path.join(temu_dir, "build", "temu"), program], temu_dir


# --------------------------------------------------------------------------
# GUI
# --------------------------------------------------------------------------
def run_gui(args):
    import tkinter as tk
    from tkinter import ttk, messagebox

    class TemuApp:
        def __init__(self, root):
            self.root = root
            self.session = None
            self.program = args.program
            root.title("TEMU 图形仿真器 - LoongArch32 Lite (实验三)")
            root.geometry("1120x760")
            root.minsize(960, 640)

            self._build_ui()
            self.restart()

        # ---------- 界面 ----------
        def _build_ui(self):
            tk_ = tk
            top = tk_.Frame(self.root, padx=8, pady=6)
            top.pack(side=tk_.TOP, fill=tk_.X)

            tk_.Label(top, text="测试程序:").pack(side=tk_.LEFT)
            self.prog_var = tk_.StringVar(value=self.program)
            tk_.Entry(top, textvariable=self.prog_var, width=12).pack(side=tk_.LEFT, padx=(4, 8))

            tk_.Button(top, text="重启/加载", command=self.restart).pack(side=tk_.LEFT, padx=3)
            tk_.Button(top, text="单步 si 1", command=lambda: self.cmd_si(1)).pack(side=tk_.LEFT, padx=3)
            tk_.Label(top, text="条数:").pack(side=tk_.LEFT, padx=(8, 0))
            self.n_var = tk_.IntVar(value=10)
            tk_.Spinbox(top, from_=1, to=100000, textvariable=self.n_var, width=7).pack(side=tk_.LEFT)
            tk_.Button(top, text="执行 N 条", command=lambda: self.cmd_si(self.n_var.get())).pack(side=tk_.LEFT, padx=3)
            tk_.Button(top, text="继续 c", command=self.cmd_continue).pack(side=tk_.LEFT, padx=3)
            tk_.Button(top, text="帮助 help", command=lambda: self.run_cmd("help", refresh=False)).pack(side=tk_.LEFT, padx=3)

            self.status_var = tk_.StringVar(value="未启动")
            tk_.Label(top, textvariable=self.status_var, fg="#1a5fb4").pack(side=tk_.RIGHT)

            body = tk_.Frame(self.root, padx=8, pady=4)
            body.pack(side=tk_.TOP, fill=tk_.BOTH, expand=True)
            body.columnconfigure(0, weight=0)
            body.columnconfigure(1, weight=1)
            body.rowconfigure(0, weight=1)

            # ---- 左：寄存器 ----
            reg_frame = tk_.LabelFrame(body, text="寄存器（info r）", padx=4, pady=4)
            reg_frame.grid(row=0, column=0, sticky="nsew", padx=(0, 6))
            self.reg_tree = ttk.Treeview(reg_frame, columns=("name", "hex", "dec"),
                                         show="headings", height=34)
            for col, txt, w in (("name", "寄存器", 70), ("hex", "十六进制", 100), ("dec", "十进制", 90)):
                self.reg_tree.heading(col, text=txt)
                self.reg_tree.column(col, width=w, anchor="center")
            self.reg_tree.pack(side=tk_.LEFT, fill=tk_.BOTH, expand=True)
            reg_sb = tk_.Scrollbar(reg_frame, orient="vertical", command=self.reg_tree.yview)
            reg_sb.pack(side=tk_.RIGHT, fill=tk_.Y)
            self.reg_tree.configure(yscrollcommand=reg_sb.set)

            right = tk_.Frame(body)
            right.grid(row=0, column=1, sticky="nsew")
            right.columnconfigure(0, weight=1)
            right.rowconfigure(0, weight=1)

            # ---- 右上：运行日志 / 反汇编 ----
            log_frame = tk_.LabelFrame(right, text="运行输出 / 反汇编", padx=4, pady=4)
            log_frame.grid(row=0, column=0, sticky="nsew")
            log_frame.columnconfigure(0, weight=1)
            log_frame.rowconfigure(0, weight=1)
            self.log_text = tk_.Text(log_frame, height=16, wrap="none", font=("Consolas", 10))
            self.log_text.grid(row=0, column=0, sticky="nsew")
            log_sb = tk_.Scrollbar(log_frame, orient="vertical", command=self.log_text.yview)
            log_sb.grid(row=0, column=1, sticky="ns")
            self.log_text.configure(yscrollcommand=log_sb.set, state="disabled")

            # ---- 右中：监视点 ----
            wp_frame = tk_.LabelFrame(right, text="监视点（w / d / info w）", padx=4, pady=4)
            wp_frame.grid(row=1, column=0, sticky="ew", pady=(6, 0))
            wp_frame.columnconfigure(0, weight=1)

            self.wp_tree = ttk.Treeview(wp_frame, columns=("no", "value", "expr"),
                                        show="headings", height=5)
            for col, txt, w in (("no", "编号", 50), ("value", "当前值", 110), ("expr", "表达式", 360)):
                self.wp_tree.heading(col, text=txt)
                self.wp_tree.column(col, width=w, anchor="w" if col == "expr" else "center")
            self.wp_tree.grid(row=0, column=0, columnspan=8, sticky="ew")

            tk_.Label(wp_frame, text="表达式:").grid(row=1, column=0, sticky="w", pady=(6, 0))
            self.wp_expr_var = tk_.StringVar(value="$t0 == 0x12345000")
            tk_.Entry(wp_frame, textvariable=self.wp_expr_var, width=30).grid(row=1, column=1, sticky="w", pady=(6, 0))
            tk_.Button(wp_frame, text="添加 w", command=self.cmd_w_add).grid(row=1, column=2, padx=4, pady=(6, 0))

            tk_.Label(wp_frame, text="编号:").grid(row=1, column=3, sticky="e", pady=(6, 0))
            self.wp_id_var = tk_.StringVar(value="0")
            tk_.Entry(wp_frame, textvariable=self.wp_id_var, width=5).grid(row=1, column=4, sticky="w", pady=(6, 0))
            tk_.Button(wp_frame, text="删除 d", command=self.cmd_w_del).grid(row=1, column=5, padx=4, pady=(6, 0))
            tk_.Button(wp_frame, text="刷新 info w", command=self.refresh_watchpoints).grid(row=1, column=6, padx=4, pady=(6, 0))

            # ---- 右下：内存扫描 + 表达式求值 ----
            mem_frame = tk_.LabelFrame(right, text="内存 / 表达式", padx=4, pady=4)
            mem_frame.grid(row=2, column=0, sticky="ew", pady=(6, 0))

            tk_.Label(mem_frame, text="x 项数 N:").grid(row=0, column=0, sticky="w")
            self.mem_n_var = tk_.StringVar(value="4")
            tk_.Entry(mem_frame, textvariable=self.mem_n_var, width=6).grid(row=0, column=1, sticky="w")
            tk_.Label(mem_frame, text="起始地址 EXPR:").grid(row=0, column=2, sticky="w", padx=(10, 0))
            self.mem_addr_var = tk_.StringVar(value="$sp")
            tk_.Entry(mem_frame, textvariable=self.mem_addr_var, width=24).grid(row=0, column=3, sticky="w")
            tk_.Button(mem_frame, text="扫描内存 x", command=self.cmd_x).grid(row=0, column=4, padx=6)

            tk_.Label(mem_frame, text="p EXPR:").grid(row=1, column=0, sticky="w", pady=(6, 0))
            self.p_expr_var = tk_.StringVar(value="$pc")
            tk_.Entry(mem_frame, textvariable=self.p_expr_var, width=30).grid(row=1, column=1, columnspan=3, sticky="w", pady=(6, 0))
            tk_.Button(mem_frame, text="求值 p", command=self.cmd_p).grid(row=1, column=4, padx=6, pady=(6, 0))

            self.result_var = tk_.StringVar(value="")
            tk_.Label(mem_frame, textvariable=self.result_var, fg="#2a7a2a").grid(
                row=2, column=0, columnspan=5, sticky="w", pady=(4, 0))

        # ---------- 日志 ----------
        def log(self, text):
            if not text:
                return
            clean = strip_ansi(text)
            # 过滤 A 组 expr.c 里的调试 Log 输出（make_token 的逐 token 打印）
            lines = [ln for ln in clean.splitlines() if "make_token] match rules" not in ln]
            if not lines:
                return
            self.log_text.configure(state="normal")
            self.log_text.insert("end", "\n".join(lines) + "\n")
            self.log_text.see("end")
            self.log_text.configure(state="disabled")

        # ---------- 会话管理 ----------
        def _start_session(self):
            self.program = self.prog_var.get().strip() or "logic"
            temu_dir = os.path.dirname(os.path.dirname(os.path.abspath(sys.argv[0])))
            if args.cmd:
                import shlex
                cmd, cwd = shlex.split(args.cmd), temu_dir
            else:
                cmd, cwd = build_default_cmd(sys.argv[0], self.program, args.temu)
            sess = TemuSession(cmd, cwd=cwd)
            banner = sess.start(timeout=8.0)
            return sess, banner

        def restart(self):
            if self.session is not None:
                self.session.close()
                self.session = None
            try:
                self.session, banner = self._start_session()
            except Exception as e:
                self.status_var.set("加载失败")
                messagebox.showerror("启动 TEMU 失败", str(e))
                return
            self.log("=== TEMU 已启动 (程序: %s) ===" % self.program)
            self.log(banner)
            self.status_var.set("已暂停（等待指令）")
            self.result_var.set("")
            self.refresh_registers()
            self.refresh_watchpoints()

        # ---------- 底层发送 ----------
        def run_cmd(self, cmd, timeout=DEFAULT_TIMEOUT, refresh=True, show=True):
            if self.session is None:
                return ""
            self.log("(temu) " + cmd)
            try:
                out = self.session.send(cmd, timeout=timeout)
            except Exception as e:
                self.status_var.set("异常")
                messagebox.showerror("命令执行失败", "命令: %s\n%s" % (cmd, e))
                return ""
            out = strip_ansi(out)
            # 非终端管道下 readline 会把输入行回显在输出开头，这里去掉重复的命令回显
            first, sep, rest = out.partition("\n")
            if first.strip() == cmd:
                out = rest
            if show:
                self.log(out)
            if "HIT GOOD TRAP" in out:
                self.status_var.set("已结束（HIT GOOD TRAP）")
            elif "Program execution has ended" in out:
                self.status_var.set("已结束（需重启）")
            elif "Watchpoint" in out and "triggered" in out:
                self.status_var.set("暂停（监视点触发）")
            elif cmd.startswith("si") or cmd == "c":
                self.status_var.set("已暂停")
            if refresh:
                self.refresh_registers()
                self.refresh_watchpoints()
            return out

        # ---------- 各功能 ----------
        def refresh_registers(self):
            if self.session is None:
                return
            try:
                out = self.session.send("info r")
            except Exception:
                return
            rows = parse_registers(strip_ansi(out))
            for iid in self.reg_tree.get_children():
                self.reg_tree.delete(iid)
            for name, hexv, dec in rows:
                self.reg_tree.insert("", "end", values=(name, "0x" + hexv, dec))

        def refresh_watchpoints(self):
            if self.session is None:
                return
            try:
                out = self.session.send("info w")
            except Exception:
                return
            rows = parse_watchpoints(strip_ansi(out))
            for iid in self.wp_tree.get_children():
                self.wp_tree.delete(iid)
            for no, val, expr in rows:
                self.wp_tree.insert("", "end", values=(no, "0x" + val, expr))

        def cmd_si(self, n):
            if self.session is None:
                return
            self.run_cmd("si %d" % max(1, int(n)))

        def cmd_continue(self):
            if self.session is None:
                return
            self.run_cmd("c", timeout=30.0)

        def cmd_w_add(self):
            if self.session is None:
                return
            expr = self.wp_expr_var.get().strip()
            if not expr:
                messagebox.showwarning("提示", "请输入监视点表达式")
                return
            self.run_cmd("w " + expr)

        def cmd_w_del(self):
            if self.session is None:
                return
            self.run_cmd("d " + self.wp_id_var.get().strip())

        def cmd_x(self):
            if self.session is None:
                return
            n = self.mem_n_var.get().strip() or "4"
            addr = self.mem_addr_var.get().strip()
            if not addr:
                messagebox.showwarning("提示", "请输入起始地址表达式")
                return
            self.run_cmd("x %s %s" % (n, addr), refresh=False)

        def cmd_p(self):
            if self.session is None:
                return
            expr = self.p_expr_var.get().strip()
            if not expr:
                return
            out = self.run_cmd("p " + expr, refresh=False, show=True)
            lines = [l.strip() for l in out.strip().splitlines() if l.strip()]
            if lines:
                self.result_var.set(lines[-1])

    root = tk.Tk()
    app = TemuApp(root)

    def on_close():
        try:
            if app.session is not None:
                app.session.close()
        finally:
            root.destroy()

    root.protocol("WM_DELETE_WINDOW", on_close)
    root.mainloop()


def main():
    parser = argparse.ArgumentParser(description="TEMU 图形界面前端")
    parser.add_argument("program", nargs="?", default="logic",
                        help="测试程序名（默认 logic，对应 loongarch_sc/src/<name>.S）")
    parser.add_argument("--temu", default=None, help="temu 可执行文件路径")
    parser.add_argument("--cmd", default=None,
                        help="完全覆盖启动命令（例如通过 wsl.exe 调用）")
    args = parser.parse_args()
    run_gui(args)


if __name__ == "__main__":
    main()