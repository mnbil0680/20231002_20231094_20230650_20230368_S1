% ============================================================
% board.pl - Board Representation for Hnefatafl (9x9)
% CS361: Artificial Intelligence - Cairo University
% ============================================================
% 
% Board encoding:
%   0  = empty cell
%   a  = attacker (black)
%   d  = defender (white soldier)
%   k  = king
%
% The board is a list of 9 rows, each row a list of 9 elements.
% Positions are 1-indexed: (Row, Col) where Row and Col in [1..9].
%
% Special squares (can participate in captures as if they were enemies):
%   Throne = (5,5)  - center square
%   Corners = (1,1),(1,9),(9,1),(9,9)
% ============================================================

:- module(board, [
    initial_board/1,
    get_cell/4,
    set_cell/5,
    empty_cell/3,
    is_corner/2,
    is_throne/2,
    is_hostile_square/4,
    print_board/1,
    board_size/1,
    find_king/3,
    find_pieces/3,
    all_pieces/3
]).

% Board is always 9x9
board_size(9).

% ============================================================
% initial_board(-Board)
% Sets up the starting position for 9x9 Hnefatafl
% ============================================================
initial_board(Board) :-
    Board = [
        [0, 0, 0, a, a, a, 0, 0, 0],  % Row 1
        [0, 0, 0, 0, a, 0, 0, 0, 0],  % Row 2
        [0, 0, 0, 0, d, 0, 0, 0, 0],  % Row 3
        [a, 0, 0, 0, d, 0, 0, 0, a],  % Row 4
        [a, a, d, d, k, d, d, a, a],  % Row 5 (king at center)
        [a, 0, 0, 0, d, 0, 0, 0, a],  % Row 6
        [0, 0, 0, 0, d, 0, 0, 0, 0],  % Row 7
        [0, 0, 0, 0, a, 0, 0, 0, 0],  % Row 8
        [0, 0, 0, a, a, a, 0, 0, 0]   % Row 9
    ].

% ============================================================
% get_cell(+Board, +Row, +Col, -Piece)
% Retrieve what piece occupies (Row, Col)
% ============================================================
get_cell(Board, Row, Col, Piece) :-
    nth1(Row, Board, RowList),
    nth1(Col, RowList, Piece).

% ============================================================
% set_cell(+Board, +Row, +Col, +Piece, -NewBoard)
% Return a new board with (Row,Col) set to Piece
% ============================================================
set_cell(Board, Row, Col, Piece, NewBoard) :-
    nth1(Row, Board, OldRow),
    set_nth(Col, OldRow, Piece, NewRow),
    set_nth(Row, Board, NewRow, NewBoard).

% Helper: replace Nth element in a list
set_nth(1, [_|T], X, [X|T]).
set_nth(N, [H|T], X, [H|T2]) :-
    N > 1,
    N1 is N - 1,
    set_nth(N1, T, X, T2).

% ============================================================
% empty_cell(+Board, +Row, +Col)
% True if the cell is empty (0)
% ============================================================
empty_cell(Board, Row, Col) :-
    get_cell(Board, Row, Col, 0).

% ============================================================
% is_corner(+Row, +Col)
% True if (Row,Col) is one of the four corner squares
% ============================================================
is_corner(1, 1).
is_corner(1, 9).
is_corner(9, 1).
is_corner(9, 9).

% ============================================================
% is_throne(+Row, +Col)
% True if (Row,Col) is the central throne (5,5)
% ============================================================
is_throne(5, 5).

% ============================================================
% is_hostile_square(+Board, +Row, +Col, +Player)
% A square is "hostile" (acts as a phantom enemy) for capture:
%   - Corners are always hostile to all pieces
%   - Throne is hostile to all pieces EXCEPT when king occupies it
% ============================================================
is_hostile_square(_Board, Row, Col, _Player) :-
    is_corner(Row, Col).
is_hostile_square(Board, Row, Col, _Player) :-
    is_throne(Row, Col),
    \+ get_cell(Board, Row, Col, k).  % throne hostile only when empty

% ============================================================
% find_king(+Board, -Row, -Col)
% Find where the king currently is
% ============================================================
find_king(Board, Row, Col) :-
    board_size(N),
    between(1, N, Row),
    between(1, N, Col),
    get_cell(Board, Row, Col, k), !.

% ============================================================
% find_pieces(+Board, +Type, -Positions)
% Find all pieces of a given type (a, d, k)
% Positions is a list of (Row,Col) pairs
% ============================================================
find_pieces(Board, Type, Positions) :-
    board_size(N),
    findall((R,C), (
        between(1, N, R),
        between(1, N, C),
        get_cell(Board, R, C, Type)
    ), Positions).

% ============================================================
% all_pieces(+Board, +Player, -Positions)
% Get all piece positions for a given player (attacker/defender)
% ============================================================
all_pieces(Board, attacker, Positions) :-
    find_pieces(Board, a, Positions).
all_pieces(Board, defender, Positions) :-
    find_pieces(Board, d, Defenders),
    find_pieces(Board, k, Kings),
    append(Defenders, Kings, Positions).

% ============================================================
% print_board(+Board)
% Print the board with labels to the console
% ============================================================
print_board(Board) :-
    nl,
    write('     1   2   3   4   5   6   7   8   9'), nl,
    write('   +---+---+---+---+---+---+---+---+---+'), nl,
    print_rows(Board, 1).

print_rows([], _).
print_rows([Row|Rest], RowNum) :-
    format('~w  |', [RowNum]),
    print_cells(Row),
    nl,
    write('   +---+---+---+---+---+---+---+---+---+'), nl,
    NextRow is RowNum + 1,
    print_rows(Rest, NextRow).

print_cells([]).
print_cells([Cell|Rest]) :-
    cell_symbol(Cell, Sym),
    format(' ~w |', [Sym]),
    print_cells(Rest).

% Symbol mapping for display
cell_symbol(0, ' ').
cell_symbol(a, 'A').  % Attacker
cell_symbol(d, 'D').  % Defender
cell_symbol(k, 'K').  % King
