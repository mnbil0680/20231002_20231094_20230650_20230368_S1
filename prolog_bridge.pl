% ============================================================
% prolog_bridge.pl - Subprocess Bridge for Python GUI
% CS361: Artificial Intelligence - Cairo University
% ============================================================
%
% All game logic lives here (Prolog). Python only drives the GUI.
%
% Commands (Prolog terms ending with '.'):
%
%   init_board
%       -> board(InitialBoard)
%
%   get_valid_moves(Board, Player, FR, FC)
%       -> moves(MoveList)
%
%   apply_move_cmd(Board, FR, FC, TR, TC)
%       -> board(NewBoard, Captured)
%
%   check_game_over(Board)
%       -> status(ongoing | defenders_win | attackers_win | no_moves_attacker | no_moves_defender)
%
%   get_ai_move(Board, Player, Depth)
%       -> move(FR,FC,TR,TC)  |  no_move
%
%   owns_piece(Board, Player, Row, Col)
%       -> yes | no
%
%   get_all_moves(Board, Player)
%       -> moves(MoveList)
% ============================================================

:- use_module(board).
:- use_module(moves).
:- use_module(capture).
:- use_module(ai).

% ============================================================
% Bridge loop
% ============================================================
bridge_loop :-
    catch(
        (read_term(Cmd, []),
         handle(Cmd),
         flush_output,
         bridge_loop),
        end_of_file,
        true
    ).

% ============================================================
% Handlers
% ============================================================

handle(init_board) :- !,
    initial_board(B), write(board(B)), write('.'), nl.

handle(get_valid_moves(Board, Player, FR, FC)) :- !,
    generate_moves(Board, Player, (FR,FC), Moves),
    write(moves(Moves)), write('.'), nl.

handle(apply_move_cmd(Board, FR, FC, TR, TC)) :- !,
    apply_move(Board, move(FR,FC,TR,TC), NewBoard, Captured),
    write(board(NewBoard, Captured)), write('.'), nl.

handle(check_game_over(Board)) :- !,
    (   find_king(Board,KR,KC), is_corner(KR,KC)
    ->  write(status(defenders_win))
    ;   king_captured(Board)
    ->  write(status(attackers_win))
    ;   generate_all_moves(Board, attacker, [])
    ->  write(status(no_moves_attacker))
    ;   generate_all_moves(Board, defender, [])
    ->  write(status(no_moves_defender))
    ;   write(status(ongoing))
    ),
    write('.'), nl.

handle(get_ai_move(Board, Player, Depth)) :- !,
    (   best_move(Board, Player, Depth, Move), Move \= none
    ->  write(Move)
    ;   generate_all_moves(Board, Player, [First|_])
    ->  write(First)
    ;   write(no_move)
    ),
    write('.'), nl.

% owns_piece: purely Prolog – no Python logic needed for piece ownership
handle(owns_piece(Board, Player, R, C)) :- !,
    (   get_cell(Board, R, C, Piece),
        piece_belongs_to(Piece, Player)
    ->  write(yes)
    ;   write(no)
    ),
    write('.'), nl.

handle(get_all_moves(Board, Player)) :- !,
    generate_all_moves(Board, Player, Moves),
    write(moves(Moves)), write('.'), nl.

handle(Unknown) :-
    format('error(unknown_command(~w)).~n', [Unknown]).

% ============================================================
:- initialization(bridge_loop, main).
