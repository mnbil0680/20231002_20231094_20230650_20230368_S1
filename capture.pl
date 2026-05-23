% ============================================================
% capture.pl - Capture Logic for Hnefatafl
% CS361: Artificial Intelligence - Cairo University
% ============================================================
%
% Custodial Capture rules:
%   - A piece is captured if it is sandwiched between TWO hostile sides
%     on OPPOSITE ends of a straight line (horizontal OR vertical).
%   - Hostile side = enemy piece (non-king) | corner square | empty throne.
%   - The King is UNARMED: cannot act as a hostile side for captures.
%   - SELF-CAPTURE: after the mover lands, if the moved piece itself is
%     sandwiched between two enemy-hostile sides, it is removed.
%   - Multiple captures per move are each checked independently.
%   - King capture uses a separate all-4-sides rule (king_captured/1).
% ============================================================

:- module(capture, [
    perform_captures/6,
    king_captured/1
]).

:- use_module(board).

% ============================================================
% perform_captures(+Board, +MR, +MC, +MoverPlayer, -FinalBoard, -AllCaptured)
% ============================================================
perform_captures(Board, MR, MC, MoverPlayer, FinalBoard, AllCaptured) :-
    Dirs = [(-1,0),(1,0),(0,-1),(0,1)],
    check_neighbor_captures(Board, MR, MC, MoverPlayer, Dirs, Board1, EnemyCap),
    check_self_capture(Board1, MR, MC, MoverPlayer, FinalBoard, SelfCap),
    append(EnemyCap, SelfCap, AllCaptured).

% ── Neighbor capture loop ─────────────────────────────────────────────────────

check_neighbor_captures(Board, _, _, _, [], Board, []).
check_neighbor_captures(Board, MR, MC, MP, [(DR,DC)|Rest], FinalBoard, AllCap) :-
    NR is MR + DR, NC is MC + DC,
    board_size(N),
    (   between(1,N,NR), between(1,N,NC)
    ->  try_capture_neighbor(Board, MR, MC, NR, NC, MP, B1, Cap1)
    ;   B1 = Board, Cap1 = []
    ),
    check_neighbor_captures(B1, MR, MC, MP, Rest, FinalBoard, RestCap),
    append(Cap1, RestCap, AllCap).

% ── Single neighbor capture ───────────────────────────────────────────────────
% Pattern: mover(MR,MC) [hostile-1] --- victim(NR,NC) --- opposite(OppR,OppC) [hostile-2]
% hostile-2 must be friendly piece (non-king) OR special square.

try_capture_neighbor(Board, MR, MC, NR, NC, MP, NewBoard, Captured) :-
    get_cell(Board, NR, NC, Victim),
    Victim \= 0,
    enemy_of(MP, Victim),
    Victim \= k,                               % king not captured here
    OppR is NR + (NR - MR), OppC is NC + (NC - MC),
    board_size(N),
    between(1,N,OppR), between(1,N,OppC),
    get_cell(Board, OppR, OppC, OppPiece),
    is_hostile_for(OppPiece, MP, Board, OppR, OppC),
    !,
    set_cell(Board, NR, NC, 0, NewBoard),
    Captured = [(NR, NC, Victim)].
try_capture_neighbor(Board, _, _, _, _, _, Board, []).

% ── Self-capture ──────────────────────────────────────────────────────────────

check_self_capture(Board, MR, MC, MP, NewBoard, Captured) :-
    get_cell(Board, MR, MC, MovedPiece),
    MovedPiece \= 0,
    MovedPiece \= k,
    opposite_player(MP, Opp),
    (   sandwiched_by_enemy(Board, MR, MC, Opp)
    ->  set_cell(Board, MR, MC, 0, NewBoard), Captured = [(MR, MC, MovedPiece)]
    ;   NewBoard = Board, Captured = []
    ).
check_self_capture(Board, _, _, _, Board, []).

sandwiched_by_enemy(Board, R, C, EnemyPlayer) :-
    LC is C-1, RC is C+1, board_size(N),
    between(1,N,LC), between(1,N,RC),
    get_cell(Board,R,LC,LP), is_hostile_for(LP,EnemyPlayer,Board,R,LC),
    get_cell(Board,R,RC,RP), is_hostile_for(RP,EnemyPlayer,Board,R,RC).
sandwiched_by_enemy(Board, R, C, EnemyPlayer) :-
    TR is R-1, BR is R+1, board_size(N),
    between(1,N,TR), between(1,N,BR),
    get_cell(Board,TR,C,TP), is_hostile_for(TP,EnemyPlayer,Board,TR,C),
    get_cell(Board,BR,C,BP), is_hostile_for(BP,EnemyPlayer,Board,BR,C).

% ============================================================
% is_hostile_for(+Piece, +ActivePlayer, +Board, +R, +C)
% A cell closes a sandwich for ActivePlayer when it holds a friendly
% non-king piece, OR is a hostile square (corner / empty throne).
% ============================================================
is_hostile_for(Piece, ActivePlayer, _Board, _R, _C) :-
    Piece \= 0, friendly_to(ActivePlayer, Piece), Piece \= k.
is_hostile_for(0, _ActivePlayer, Board, R, C) :-
    is_hostile_square(Board, R, C, _).

% ============================================================
% Piece-ownership helpers
% ============================================================
friendly_to(attacker, a).
friendly_to(defender, d).
friendly_to(defender, k).

enemy_of(attacker, d).
enemy_of(attacker, k).
enemy_of(defender, a).

opposite_player(attacker, defender).
opposite_player(defender, attacker).

% ============================================================
% king_captured(+Board)
% King is surrounded on all 4 sides by: attacker | corner | empty throne | edge.
% ============================================================
king_captured(Board) :-
    find_king(Board, KR, KC),
    board_size(N),
    Dirs = [(-1,0),(1,0),(0,-1),(0,1)],
    maplist(king_side_hostile(Board, KR, KC, N), Dirs).

king_side_hostile(Board, KR, KC, N, (DR,DC)) :-
    NR is KR+DR, NC is KC+DC,
    (   \+ between(1,N,NR) ; \+ between(1,N,NC)
    ;   between(1,N,NR), between(1,N,NC),
        (   is_corner(NR,NC)
        ;   is_throne(NR,NC), \+ get_cell(Board,NR,NC,k)
        ;   get_cell(Board,NR,NC,a)
        )
    ).
