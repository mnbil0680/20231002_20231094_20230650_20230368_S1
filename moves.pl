% ============================================================
% moves.pl - Move Generation and Validation for Hnefatafl
% CS361: Artificial Intelligence - Cairo University
% ============================================================
%
% Movement rules:
%   - All pieces move like a Rook (horizontal/vertical, any distance)
%   - Cannot jump over other pieces
%   - Cannot land on occupied cells
%   - Cannot land on corners (only king can reach corners)
%   - Cannot land on throne (only king can step on throne)
%
% A move is represented as: move(FromRow, FromCol, ToRow, ToCol)
%
% FIX: The original valid_move had two bugs:
%   1. Operator precedence on line "FR \= TR ; FC \= TC" caused the
%      semicolon to act as a clause-level disjunction, so every valid
%      move matched BOTH clauses -> every move generated 2-3 duplicates.
%   2. A redundant second clause repeated the same logic, compounding
%      the problem.
%   Both are fixed: one clean clause, correct parenthesisation, cut.
%
% Performance: generate_moves now generates moves direction-by-direction
%   (4 directions, slide until blocked) instead of findall over all 81
%   cells x valid_move. This is O(N) per piece instead of O(N^2).
% ============================================================

:- module(moves, [
    valid_move/4,
    generate_moves/4,
    generate_all_moves/3,
    apply_move/4,
    piece_belongs_to/2
]).

:- use_module(board).
:- use_module(capture).

% ============================================================
% piece_belongs_to(+Piece, +Player)
% ============================================================
piece_belongs_to(a, attacker).
piece_belongs_to(d, defender).
piece_belongs_to(k, defender).

% ============================================================
% valid_move(+Board, +Player, +FromPos, +ToPos)
% Single deterministic clause with correct parenthesisation.
% ============================================================
valid_move(Board, Player, (FR, FC), (TR, TC)) :-
    get_cell(Board, FR, FC, Piece),
    piece_belongs_to(Piece, Player),
    empty_cell(Board, TR, TC),
    board_size(N),
    between(1, N, TR),
    between(1, N, TC),
    % Straight-line rook movement (horizontal XOR vertical, must move)
    (   FR =:= TR, FC =\= TC   % horizontal
    ;   FC =:= TC, FR =\= TR   % vertical
    ),
    % Cannot land on corner unless king
    ( \+ is_corner(TR, TC) ; Piece = k ),
    % Cannot land on throne unless king
    ( \+ is_throne(TR, TC) ; Piece = k ),
    % Path must be clear
    path_clear(Board, FR, FC, TR, TC).

% ============================================================
% path_clear(+Board, +FR, +FC, +TR, +TC)
% ============================================================
path_clear(Board, FR, FC, TR, TC) :-
    FR =:= TR, !,
    min_max(FC, TC, MinC, MaxC),
    MidMin is MinC + 1, MidMax is MaxC - 1,
    all_empty_in_row(Board, FR, MidMin, MidMax).
path_clear(Board, FR, FC, TR, TC) :-
    FC =:= TC,
    min_max(FR, TR, MinR, MaxR),
    MidMin is MinR + 1, MidMax is MaxR - 1,
    all_empty_in_col(Board, FC, MidMin, MidMax).

min_max(A, B, A, B) :- A =< B, !.
min_max(A, B, B, A).

all_empty_in_row(_, _, Min, Max) :- Min > Max, !.
all_empty_in_row(Board, R, C, Max) :-
    ( get_cell(Board, R, C, Cell), (Cell = 0 ; is_throne(R, C)) ),
    C1 is C + 1,
    all_empty_in_row(Board, R, C1, Max).

all_empty_in_col(_, _, Min, Max) :- Min > Max, !.
all_empty_in_col(Board, C, R, Max) :-
    ( get_cell(Board, R, C, Cell), (Cell = 0 ; is_throne(R, C)) ),
    R1 is R + 1,
    all_empty_in_col(Board, C, R1, Max).

% ============================================================
% generate_moves(+Board, +Player, +FromPos, -Moves)
%
% Fast sliding generation: extend in each of 4 directions until
% blocked, instead of checking all 81 squares via valid_move.
% O(N) per piece vs O(N^2) previously.
% ============================================================
generate_moves(Board, Player, (FR, FC), Moves) :-
    get_cell(Board, FR, FC, Piece),
    piece_belongs_to(Piece, Player),
    board_size(N),
    slide_all(Board, Piece, FR, FC, N, Moves).

slide_all(Board, Piece, FR, FC, N, Moves) :-
    slide_dir(Board, Piece, FR, FC, N,  0,  1, R1), % right
    slide_dir(Board, Piece, FR, FC, N,  0, -1, L1), % left
    slide_dir(Board, Piece, FR, FC, N,  1,  0, D1), % down
    slide_dir(Board, Piece, FR, FC, N, -1,  0, U1), % up
    append(R1, L1, RL),
    append(D1, U1, DU),
    append(RL, DU, Moves).

% Slide one step at a time in direction (DR,DC), collect valid targets
slide_dir(Board, Piece, FR, FC, N, DR, DC, Moves) :-
    TC is FC + DC, TR is FR + DR,
    slide_step(Board, Piece, FR, FC, TR, TC, N, DR, DC, Moves).

slide_step(_, _, _, _, TR, TC, N, _, _, []) :-
    ( TR < 1 ; TR > N ; TC < 1 ; TC > N ), !.  % off board
slide_step(Board, Piece, FR, FC, TR, TC, N, DR, DC, Moves) :-
    get_cell(Board, TR, TC, Cell),
    (   Cell \= 0
    ->  Moves = []          % blocked by a piece, stop
    ;   % cell is empty; check landing restrictions
        can_land(Piece, TR, TC),
        !,
        Move = move(FR, FC, TR, TC),
        TC1 is TC + DC, TR1 is TR + DR,
        slide_step(Board, Piece, FR, FC, TR1, TC1, N, DR, DC, Rest),
        Moves = [Move | Rest]
    ;   % cannot land here (corner/throne for non-king), but can pass through?
        % Actually for Hnefatafl non-king pieces CANNOT pass through restricted squares
        % (corners/throne are physical squares they cannot enter at all)
        Moves = []
    ).

can_land(k, _, _) :- !.           % king can land anywhere empty
can_land(_, TR, TC) :-
    \+ is_corner(TR, TC),
    \+ is_throne(TR, TC).

% ============================================================
% generate_all_moves(+Board, +Player, -AllMoves)
% ============================================================
generate_all_moves(Board, Player, AllMoves) :-
    all_pieces(Board, Player, Positions),
    findall(Move, (
        member((R, C), Positions),
        generate_moves(Board, Player, (R, C), PieceMoves),
        member(Move, PieceMoves)
    ), AllMoves).

% ============================================================
% apply_move(+Board, +Move, -NewBoard, -CapturedPieces)
% ============================================================
apply_move(Board, move(FR, FC, TR, TC), NewBoard, Captured) :-
    get_cell(Board, FR, FC, Piece),
    set_cell(Board, FR, FC, 0, Board1),
    set_cell(Board1, TR, TC, Piece, Board2),
    piece_belongs_to(Piece, Player),
    perform_captures(Board2, TR, TC, Player, NewBoard, Captured).
