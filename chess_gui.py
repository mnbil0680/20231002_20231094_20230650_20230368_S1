"""
chess_gui.py  –  Hnefatafl GUI (Python/Tkinter)
CS361 Artificial Intelligence – Cairo University

ALL game logic lives in Prolog.
Python's only job: draw the board and relay clicks.
"""

import tkinter as tk
from tkinter import messagebox
import subprocess, threading, re, os, sys

# ── Visual constants ──────────────────────────────────────────────────────────
BG           = "#1a1208"
BOARD_LIGHT  = "#c8a96e"
BOARD_DARK   = "#a07840"
THRONE_CLR   = "#7a3a00"
CORNER_CLR   = "#2a1800"
BORDER_CLR   = "#5c3a00"
HIGHLIGHT    = "#ffe066"
VALID_CLR    = "#88ff88"
CAPTURE_CLR  = "#ff4444"

ATTACKER_BODY = "#1a1a2e";  ATTACKER_BORD = "#4444aa"
DEFENDER_BODY = "#f5f0e0";  DEFENDER_BORD = "#8b7340"
KING_BODY     = "#ffd700";  KING_BORD     = "#8b6914"
TEXT_GOLD     = "#d4a030";  TEXT_LIGHT    = "#f5ead8";  TEXT_DIM = "#8a7058"

CELL   = 72
MARGIN = 12
PIECE  = 26

# ─────────────────────────────────────────────────────────────────────────────

class PrologBridge:
    """Thin wrapper around the swipl subprocess.  No game logic here."""

    def __init__(self, prolog_dir):
        self.prolog_dir = prolog_dir
        self.proc = None

    def start(self):
        bridge = os.path.join(self.prolog_dir, "prolog_bridge.pl")
        self.proc = subprocess.Popen(
            ["swipl", bridge],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, text=True, cwd=self.prolog_dir
        )

    def _send(self, term: str) -> str:
        if not self.proc:
            raise RuntimeError("Prolog not started")
        self.proc.stdin.write(term + ".\n")
        self.proc.stdin.flush()
        return self.proc.stdout.readline().strip()

    # ── Public API ─────────────────────────────────────────────────────────

    def init_board(self):
        return self._parse_board(self._send("init_board"))

    def get_valid_moves(self, board, player, fr, fc):
        bt = self._board_term(board)
        return self._parse_moves(self._send(f"get_valid_moves({bt},{player},{fr},{fc})"))

    def apply_move(self, board, fr, fc, tr, tc):
        bt = self._board_term(board)
        return self._parse_apply(self._send(f"apply_move_cmd({bt},{fr},{fc},{tr},{tc})"))

    def get_ai_move(self, board, player, depth):
        bt = self._board_term(board)
        return self._parse_move(self._send(f"get_ai_move({bt},{player},{depth})"))

    def check_game_over(self, board):
        bt = self._board_term(board)
        raw = self._send(f"check_game_over({bt})")
        m = re.search(r"status\((\w+)\)", raw)
        return m.group(1) if m else "ongoing"

    def owns_piece(self, board, player, row, col):
        """Ask Prolog if (row,col) belongs to player. Returns bool."""
        bt = self._board_term(board)
        raw = self._send(f"owns_piece({bt},{player},{row},{col})")
        return raw.strip().startswith("yes")

    def stop(self):
        if self.proc:
            try:
                self.proc.stdin.close()
                self.proc.terminate()
            except Exception:
                pass

    # ── Parsers ─────────────────────────────────────────────────────────────

    def _parse_board(self, raw):
        m = re.search(r"board\((\[.*\])\)", raw, re.DOTALL)
        return self._parse_lol(m.group(1)) if m else None

    def _parse_apply(self, raw):
        m = re.search(r"board\((\[.*\]),(\[.*\])\)", raw, re.DOTALL)
        if not m:
            return None, []
        return self._parse_lol(m.group(1)), self._parse_captured(m.group(2))

    def _parse_moves(self, raw):
        m = re.search(r"moves\(\[(.*?)\]\)", raw, re.DOTALL)
        if not m or not m.group(1).strip():
            return []
        return [(int(a),int(b),int(c),int(d))
                for a,b,c,d in re.findall(r"move\((\d+),(\d+),(\d+),(\d+)\)", m.group(1))]

    def _parse_move(self, raw):
        mm = re.search(r"move\((\d+),(\d+),(\d+),(\d+)\)", raw)
        return (int(mm.group(1)),int(mm.group(2)),int(mm.group(3)),int(mm.group(4))) if mm else None

    def _parse_captured(self, raw):
        return [(int(a),int(b),p)
                for a,b,p in re.findall(r"\((\d+),(\d+),(\w+)\)", raw)]

    def _parse_lol(self, s):
        return [[c.strip() for c in row.group(1).split(",")]
                for row in re.finditer(r"\[([^\[\]]*)\]", s)]

    def _board_term(self, board):
        return "[" + ",".join("["+",".join(r)+"]" for r in board) + "]"


# ─────────────────────────────────────────────────────────────────────────────

class HnefataflGUI:

    def __init__(self, root, prolog_dir):
        self.root = root
        self.root.title("Hnefatafl — Viking Chess")
        self.root.configure(bg=BG)
        self.root.resizable(False, False)

        self.bridge = PrologBridge(prolog_dir)

        # Game state
        self.board          = None
        self.current_player = "attacker"   # whose turn it is
        self.human_player   = "attacker"   # (vs_ai only)
        self.ai_depth       = 2
        self.game_mode      = "vs_ai"      # "vs_ai" | "vs_human"
        self.selected       = None         # (row,col) or None
        self.valid_moves    = []
        self.ai_thinking    = False
        self.game_over      = False

        self._build_ui()
        self._show_setup_dialog()

    # ── UI layout ─────────────────────────────────────────────────────────────

    def _build_ui(self):
        bs = CELL * 9 + MARGIN * 2
        self.canvas = tk.Canvas(self.root, width=bs, height=bs,
                                bg=BG, highlightthickness=0)
        self.canvas.pack(side=tk.LEFT, padx=20, pady=20)
        self.canvas.bind("<Button-1>", self._on_click)

        right = tk.Frame(self.root, bg=BG, width=220)
        right.pack(side=tk.RIGHT, fill=tk.Y, padx=(0,20), pady=20)
        right.pack_propagate(False)

        tk.Label(right, text="HNEFATAFL", font=("Georgia",18,"bold"),
                 fg=TEXT_GOLD, bg=BG).pack(pady=(10,0))
        tk.Label(right, text="Viking Chess", font=("Georgia",10,"italic"),
                 fg=TEXT_DIM, bg=BG).pack(pady=(0,20))

        sf = tk.Frame(right, bg="#2a1a08", bd=1, relief="solid")
        sf.pack(fill=tk.X, padx=10, pady=5)
        self.status_var = tk.StringVar(value="Setting up…")
        tk.Label(sf, textvariable=self.status_var, font=("Georgia",11),
                 fg=TEXT_LIGHT, bg="#2a1a08", wraplength=190,
                 justify=tk.CENTER, pady=10).pack()

        self.turn_var = tk.StringVar(value="")
        tk.Label(right, textvariable=self.turn_var,
                 font=("Courier",10,"bold"), fg=TEXT_GOLD, bg=BG,
                 wraplength=200, justify=tk.CENTER).pack(pady=8)

        tk.Frame(right, bg=BORDER_CLR, height=1).pack(fill=tk.X, padx=10, pady=10)
        tk.Label(right, text="PIECES", font=("Georgia",9,"bold"),
                 fg=TEXT_DIM, bg=BG).pack()
        for sym,lbl,clr in [("▲","Attacker",ATTACKER_BORD),
                              ("◆","Defender",DEFENDER_BORD),
                              ("★","King",KING_BODY)]:
            row = tk.Frame(right, bg=BG); row.pack(anchor="w", padx=16, pady=2)
            tk.Label(row, text=sym, fg=clr, bg=BG,
                     font=("Georgia",14)).pack(side=tk.LEFT)
            tk.Label(row, text=f"  {lbl}", fg=TEXT_DIM, bg=BG,
                     font=("Georgia",9)).pack(side=tk.LEFT)

        tk.Frame(right, bg=BORDER_CLR, height=1).pack(fill=tk.X, padx=10, pady=10)
        for clr,lbl in [(HIGHLIGHT,"Selected piece"),
                         (VALID_CLR,"Valid move target"),
                         (CAPTURE_CLR,"Captured square")]:
            row = tk.Frame(right, bg=BG); row.pack(anchor="w", padx=16, pady=2)
            tk.Label(row, width=2, bg=clr).pack(side=tk.LEFT)
            tk.Label(row, text=f"  {lbl}", fg=TEXT_DIM, bg=BG,
                     font=("Georgia",9)).pack(side=tk.LEFT)

        tk.Frame(right, bg=BORDER_CLR, height=1).pack(fill=tk.X, padx=10, pady=10)
        tk.Button(right, text="NEW GAME", font=("Georgia",11,"bold"),
                  bg=THRONE_CLR, fg=TEXT_GOLD, activebackground="#a04a00",
                  activeforeground=TEXT_GOLD, relief="flat", padx=10, pady=6,
                  command=self._new_game).pack(pady=6, fill=tk.X, padx=10)

    # ── Setup dialog ──────────────────────────────────────────────────────────

    def _show_setup_dialog(self):
        dlg = tk.Toplevel(self.root)
        dlg.title("Game Setup"); dlg.configure(bg=BG)
        dlg.resizable(False, False); dlg.grab_set()

        tk.Label(dlg, text="HNEFATAFL", font=("Georgia",20,"bold"),
                 fg=TEXT_GOLD, bg=BG).pack(pady=(20,4))
        tk.Label(dlg, text="Viking Chess — CS361 AI Project",
                 font=("Georgia",10,"italic"), fg=TEXT_DIM, bg=BG).pack()
        tk.Frame(dlg, bg=BORDER_CLR, height=1).pack(fill=tk.X, padx=20, pady=14)

        # ── Mode ──────────────────────────────────────────────────────────
        tk.Label(dlg, text="Game mode:", font=("Georgia",12),
                 fg=TEXT_LIGHT, bg=BG).pack(pady=(0,6))
        mode_var = tk.StringVar(value="vs_ai")

        ai_frame  = tk.Frame(dlg, bg=BG)
        pvp_frame = tk.Frame(dlg, bg=BG)

        def on_mode(*_):
            if mode_var.get() == "vs_ai":
                pvp_frame.pack_forget()
                ai_frame.pack(fill=tk.X)
            else:
                ai_frame.pack_forget()
                pvp_frame.pack(fill=tk.X)
            dlg.update_idletasks()

        for val,lbl in [("vs_ai",   "🤖  Player vs AI"),
                         ("vs_human","👥  Player vs Player  (shared screen)")]:
            tk.Radiobutton(dlg, text=lbl, variable=mode_var, value=val,
                           font=("Georgia",11), fg=TEXT_LIGHT, bg=BG,
                           selectcolor=THRONE_CLR, activebackground=BG,
                           activeforeground=TEXT_GOLD,
                           command=on_mode).pack(anchor="w", padx=30)

        tk.Frame(dlg, bg=BORDER_CLR, height=1).pack(fill=tk.X, padx=20, pady=14)

        # ── AI options ─────────────────────────────────────────────────────
        side_var = tk.StringVar(value="attacker")
        tk.Label(ai_frame, text="Your side:", font=("Georgia",12),
                 fg=TEXT_LIGHT, bg=BG).pack(pady=(0,6))
        for val,lbl in [("attacker","⚔  Attacker (moves first)"),
                         ("defender","🛡  Defender (protect the King)")]:
            tk.Radiobutton(ai_frame, text=lbl, variable=side_var, value=val,
                           font=("Georgia",11), fg=TEXT_LIGHT, bg=BG,
                           selectcolor=THRONE_CLR, activebackground=BG,
                           activeforeground=TEXT_GOLD).pack(anchor="w", padx=30)
        tk.Frame(ai_frame, bg=BORDER_CLR, height=1).pack(fill=tk.X, padx=20, pady=10)

        diff_var = tk.StringVar(value="2")
        tk.Label(ai_frame, text="Difficulty:", font=("Georgia",12),
                 fg=TEXT_LIGHT, bg=BG).pack(pady=(0,6))
        for val,lbl in [("2","Easy  (depth 2)"),("3","Medium (depth 3)"),("4","Hard (depth 4)")]:
            tk.Radiobutton(ai_frame, text=lbl, variable=diff_var, value=val,
                           font=("Georgia",11), fg=TEXT_LIGHT, bg=BG,
                           selectcolor=THRONE_CLR, activebackground=BG,
                           activeforeground=TEXT_GOLD).pack(anchor="w", padx=30)
        tk.Frame(ai_frame, bg=BORDER_CLR, height=1).pack(fill=tk.X, padx=20, pady=10)

        # ── PvP note ───────────────────────────────────────────────────────
        tk.Label(pvp_frame,
                 text="Both players share this screen.\nAttacker ⚔ moves first.",
                 font=("Georgia",11,"italic"), fg=TEXT_DIM, bg=BG,
                 justify=tk.CENTER).pack(pady=10)
        tk.Frame(pvp_frame, bg=BORDER_CLR, height=1).pack(fill=tk.X, padx=20, pady=4)

        # Show AI options by default
        ai_frame.pack(fill=tk.X)

        # ── Start ──────────────────────────────────────────────────────────
        def start():
            self.game_mode    = mode_var.get()
            self.human_player = side_var.get()
            self.ai_depth     = int(diff_var.get())
            dlg.destroy()
            self._start_game()

        tk.Button(dlg, text="START GAME", font=("Georgia",13,"bold"),
                  bg=THRONE_CLR, fg=TEXT_GOLD, relief="flat",
                  padx=20, pady=8, command=start).pack(pady=(0,20))

        dlg.update_idletasks()
        dlg.geometry(f"+{self.root.winfo_x()+60}+{self.root.winfo_y()+60}")
        self.root.wait_window(dlg)

    # ── Game flow ─────────────────────────────────────────────────────────────

    def _start_game(self):
        try:
            self.bridge.start()
            self.board = self.bridge.init_board()
        except FileNotFoundError:
            messagebox.showerror(
                "SWI-Prolog not found",
                "Could not launch 'swipl'.\n\n"
                "Install SWI-Prolog and add it to your PATH.\n"
                "Download: https://www.swi-prolog.org/download/stable"
            )
            self.root.destroy()
            return

        self.current_player = "attacker"
        self.selected       = None
        self.valid_moves    = []
        self.game_over      = False
        self.ai_thinking    = False

        self._draw_board()
        self._update_status()

        # If AI plays attacker it goes first
        if self.game_mode == "vs_ai" and self.current_player != self.human_player:
            self._ai_move()

    def _new_game(self):
        self.bridge.stop()
        self._show_setup_dialog()

    def _update_status(self):
        side = "Attacker ⚔" if self.current_player == "attacker" else "Defender 🛡"
        if self.game_mode == "vs_human":
            self.turn_var.set(f"PLAYER TURN\n{side}")
            self.status_var.set("Click a piece, then its destination.")
        else:
            you = (self.current_player == self.human_player)
            self.turn_var.set(f"{'YOUR' if you else 'AI'} TURN\n{side}")
            if self.ai_thinking:
                self.status_var.set("⚙ AI is thinking…")
            elif you:
                self.status_var.set("Click a piece, then its destination.")
            else:
                self.status_var.set("AI is making its move…")

    # ── Drawing ───────────────────────────────────────────────────────────────

    def _cell_xy(self, row, col):
        return MARGIN+(col-1)*CELL+CELL//2, MARGIN+(row-1)*CELL+CELL//2

    def _draw_board(self, flash=None):
        self.canvas.delete("all")
        flash = flash or set()
        corners = {(1,1),(1,9),(9,1),(9,9)}

        valid_targets = {(tr,tc) for _,_,tr,tc in self.valid_moves}

        for r in range(1,10):
            for c in range(1,10):
                x,y   = self._cell_xy(r,c)
                x0,y0 = x-CELL//2, y-CELL//2
                x1,y1 = x+CELL//2, y+CELL//2

                fill = (CORNER_CLR if (r,c) in corners
                        else THRONE_CLR if (r,c)==(5,5)
                        else BOARD_LIGHT if (r+c)%2==0 else BOARD_DARK)
                self.canvas.create_rectangle(x0,y0,x1,y1, fill=fill,
                                             outline=BORDER_CLR, width=1)
                if self.selected == (r,c):
                    self.canvas.create_rectangle(x0+2,y0+2,x1-2,y1-2,
                                                 fill="", outline=HIGHLIGHT, width=3)
                if (r,c) in valid_targets:
                    self.canvas.create_oval(x-10,y-10,x+10,y+10,
                                            fill=VALID_CLR, outline="")
                if (r,c) in flash:
                    self.canvas.create_rectangle(x0+2,y0+2,x1-2,y1-2,
                                                 fill=CAPTURE_CLR, outline="",
                                                 stipple="gray50")
                if (r,c) in corners:
                    self.canvas.create_text(x,y, text="✦", fill="#664422",
                                            font=("Georgia",18))
                if (r,c) == (5,5):
                    self.canvas.create_text(x,y, text="⊕", fill="#a05010",
                                            font=("Georgia",20))
                if self.board:
                    self._draw_piece(self.board[r-1][c-1], x, y)

        # Column / row labels
        for i in range(9):
            x,_ = self._cell_xy(1,i+1); _,yr = self._cell_xy(i+1,1)
            self.canvas.create_text(x, MARGIN//2, text=str(i+1),
                                    fill=TEXT_DIM, font=("Courier",10))
            self.canvas.create_text(MARGIN//2, yr, text=str(i+1),
                                    fill=TEXT_DIM, font=("Courier",10))

    def _draw_piece(self, cell, x, y):
        p = PIECE
        if cell == "a":
            self.canvas.create_oval(x-p,y-p,x+p,y+p,
                                    fill=ATTACKER_BODY, outline=ATTACKER_BORD, width=2)
            self.canvas.create_text(x,y, text="▲", fill=ATTACKER_BORD,
                                    font=("Georgia",16,"bold"))
        elif cell == "d":
            self.canvas.create_oval(x-p,y-p,x+p,y+p,
                                    fill=DEFENDER_BODY, outline=DEFENDER_BORD, width=2)
            self.canvas.create_text(x,y, text="◆", fill=DEFENDER_BORD,
                                    font=("Georgia",14,"bold"))
        elif cell == "k":
            self.canvas.create_oval(x-p-3,y-p-3,x+p+3,y+p+3,
                                    fill=KING_BODY, outline=KING_BORD, width=3)
            self.canvas.create_text(x,y, text="★", fill=KING_BORD,
                                    font=("Georgia",18,"bold"))

    # ── Click handling ────────────────────────────────────────────────────────

    def _on_click(self, event):
        if self.game_over or self.ai_thinking:
            return
        # In vs_ai mode, block clicks when it is the AI's turn
        if self.game_mode == "vs_ai" and self.current_player != self.human_player:
            return

        col = (event.x - MARGIN) // CELL + 1
        row = (event.y - MARGIN) // CELL + 1
        if not (1 <= row <= 9 and 1 <= col <= 9):
            return

        if self.selected is None:
            self._try_select(row, col)
        else:
            move = next(((fr,fc,tr,tc) for fr,fc,tr,tc in self.valid_moves
                         if tr==row and tc==col), None)
            if move:
                self._human_move(*move)
            else:
                # Deselect then try to select the new cell
                self.selected    = None
                self.valid_moves = []
                self._try_select(row, col)

    def _try_select(self, row, col):
        """Ask Prolog whether the current player owns this cell."""
        # In PvP, active player is current_player; in vs_ai it's also current_player
        # (we blocked the click above if it's the AI's turn)
        active = self.current_player
        if self.bridge.owns_piece(self.board, active, row, col):
            self.selected    = (row, col)
            self.valid_moves = self.bridge.get_valid_moves(self.board, active, row, col)
        else:
            self.selected    = None
            self.valid_moves = []
        self._draw_board()

    # ── Move execution ────────────────────────────────────────────────────────

    def _human_move(self, fr, fc, tr, tc):
        new_board, captured = self.bridge.apply_move(self.board, fr, fc, tr, tc)
        if new_board is None:
            self.status_var.set("⚠ Engine error – invalid move returned")
            return
        flash = {(r,c) for r,c,_ in captured}
        self.board       = new_board
        self.selected    = None
        self.valid_moves = []
        self._draw_board(flash=flash)
        if flash:
            self.root.after(400, self._draw_board)
        self._check_end_then(self._switch_turn)

    def _switch_turn(self):
        self.current_player = ("defender" if self.current_player == "attacker"
                               else "attacker")
        self._update_status()
        if self.game_mode == "vs_ai" and self.current_player != self.human_player:
            self.root.after(300, self._ai_move)

    def _ai_move(self):
        self.ai_thinking = True
        self._update_status()

        def think():
            move = self.bridge.get_ai_move(self.board, self.current_player, self.ai_depth)
            self.root.after(0, lambda: self._apply_ai_move(move))

        threading.Thread(target=think, daemon=True).start()

    def _apply_ai_move(self, move):
        self.ai_thinking = False
        if move is None:
            self.status_var.set("AI has no moves — you win!")
            self.game_over = True
            return
        fr,fc,tr,tc = move
        new_board, captured = self.bridge.apply_move(self.board, fr, fc, tr, tc)
        if new_board is None:
            self.status_var.set("⚠ AI move failed")
            return
        flash = {(r,c) for r,c,_ in captured}
        self.board = new_board
        self._draw_board(flash=flash)
        if flash:
            self.root.after(400, self._draw_board)
        self._check_end_then(self._switch_turn)

    def _check_end_then(self, callback):
        status = self.bridge.check_game_over(self.board)
        if status == "defenders_win":
            self._draw_board()
            self._announce("🛡 DEFENDERS WIN!\nThe King has escaped to a corner!")
        elif status == "attackers_win":
            self._draw_board()
            self._announce("⚔ ATTACKERS WIN!\nThe King has been captured!")
        elif status == "no_moves_attacker":
            self._draw_board()
            self._announce("🛡 DEFENDERS WIN!\nAttacker has no moves left!")
        elif status == "no_moves_defender":
            self._draw_board()
            self._announce("⚔ ATTACKERS WIN!\nDefender has no moves left!")
        else:
            callback()

    def _announce(self, msg):
        self.game_over = True
        self.status_var.set(msg)
        self.turn_var.set("Game Over")
        messagebox.showinfo("Game Over", msg)


# ─────────────────────────────────────────────────────────────────────────────

def main():
    prolog_dir  = os.path.dirname(os.path.abspath(__file__))
    bridge_file = os.path.join(prolog_dir, "prolog_bridge.pl")
    if not os.path.exists(bridge_file):
        print(f"ERROR: Cannot find prolog_bridge.pl in {prolog_dir}")
        sys.exit(1)

    root = tk.Tk()
    root.configure(bg=BG)
    root.update_idletasks()
    w, h = 920, 700
    sw, sh = root.winfo_screenwidth(), root.winfo_screenheight()
    root.geometry(f"{w}x{h}+{(sw-w)//2}+{(sh-h)//2}")

    app = HnefataflGUI(root, prolog_dir)
    root.protocol("WM_DELETE_WINDOW", lambda: (app.bridge.stop(), root.destroy()))
    root.mainloop()


if __name__ == "__main__":
    main()
