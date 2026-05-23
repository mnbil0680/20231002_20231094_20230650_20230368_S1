% ============================================================
% controller.pl - Game Controller for Hnefatafl
% CS361: Artificial Intelligence - Cairo University
% ============================================================
%
% Usage in SWI-Prolog console:
%   ?- [controller].
%   ?- play.
%
% The controller now asks for:
%   1. Game mode: PvP (two humans) or PvAI (human vs computer)
%   2. (PvAI only) Which side the human plays
%   3. (PvAI only) Difficulty level
% ============================================================

:- use_module(board).
:- use_module(moves).
:- use_module(capture).
:- use_module(ai).

% ============================================================
% play/0 – entry point
% ============================================================
play :-
    nl,
    write('================================================'), nl,
    write('      HNEFATAFL - Viking Chess (9x9)'), nl,
    write('      CS361 AI Project - Cairo University'), nl,
    write('================================================'), nl,
    write('Pieces:  A = Attacker   D = Defender   K = King'), nl,
    write('Corners and empty Throne act as hostile squares.'), nl,
    nl,
    choose_mode(Mode),
    setup_game(Mode, HumanSide, Depth),
    initial_board(Board),
    print_board(Board),
    game_loop(Board, attacker, Mode, HumanSide, Depth).

% ============================================================
% choose_mode(-Mode)   Mode = pvp | pvai
% ============================================================
choose_mode(Mode) :-
    write('Select game mode:'), nl,
    write('  1. Player vs Player  (two humans, same console)'), nl,
    write('  2. Player vs AI'), nl,
    write('Enter 1 or 2: '),
    read_term(Choice, []),
    (   Choice =:= 1 -> Mode = pvp
    ;   Choice =:= 2 -> Mode = pvai
    ;   write('Invalid choice, please enter 1 or 2.'), nl,
        choose_mode(Mode)
    ).

% ============================================================
% setup_game(+Mode, -HumanSide, -Depth)
% HumanSide is ignored for pvp.
% ============================================================
setup_game(pvp, both, 0) :-
    nl, write('--- Player vs Player mode ---'), nl,
    write('Attacker moves first. Both players enter moves on this console.'), nl, nl.

setup_game(pvai, HumanSide, Depth) :-
    nl, write('--- Player vs AI mode ---'), nl,
    choose_side(HumanSide),
    choose_difficulty(Depth).

choose_side(Side) :-
    write('Choose your side:'), nl,
    write('  1. Attacker  (Black, moves first)'), nl,
    write('  2. Defender  (White, protect the King)'), nl,
    write('Enter 1 or 2: '),
    read_term(Choice, []),
    (   Choice =:= 1 -> Side = attacker
    ;   Choice =:= 2 -> Side = defender
    ;   write('Invalid choice.'), nl, choose_side(Side)
    ).

choose_difficulty(Depth) :-
    write('Choose difficulty:'), nl,
    write('  1. Easy    (depth 2)'), nl,
    write('  2. Medium  (depth 3)'), nl,
    write('  3. Hard    (depth 4)'), nl,
    write('Enter 1, 2 or 3: '),
    read_term(Choice, []),
    (   Choice =:= 1 -> Depth = 2
    ;   Choice =:= 2 -> Depth = 3
    ;   Choice =:= 3 -> Depth = 4
    ;   write('Invalid choice.'), nl, choose_difficulty(Depth)
    ).

% ============================================================
% game_loop(+Board, +CurrentPlayer, +Mode, +HumanSide, +Depth)
% ============================================================
game_loop(Board, CurrentPlayer, Mode, HumanSide, Depth) :-
    check_terminal(Board, CurrentPlayer, Done),
    (   Done = true
    ->  true
    ;   nl, format('--- ~w\'s turn ---~n', [CurrentPlayer]),
        play_turn(Board, CurrentPlayer, Mode, HumanSide, Depth, NewBoard),
        print_board(NewBoard),
        opposite_player(CurrentPlayer, Next),
        game_loop(NewBoard, Next, Mode, HumanSide, Depth)
    ).

% ── Dispatch human/AI for each turn ───────────────────────────────────────────

% PvP: always human
play_turn(Board, Player, pvp, _HumanSide, _Depth, NewBoard) :-
    human_turn(Board, Player, NewBoard).

% PvAI: it's the human's turn
play_turn(Board, Player, pvai, Player, _Depth, NewBoard) :-
    human_turn(Board, Player, NewBoard).

% PvAI: it's the AI's turn
play_turn(Board, Player, pvai, HumanSide, Depth, NewBoard) :-
    Player \= HumanSide,
    computer_turn(Board, Player, Depth, NewBoard).

% ============================================================
% check_terminal(+Board, +CurrentPlayer, -Done)
% ============================================================
check_terminal(Board, _, true) :-
    find_king(Board, KR, KC), is_corner(KR, KC), !,
    nl, write('============================================'), nl,
    write('  DEFENDERS WIN! The King has escaped!'), nl,
    format('  King reached corner (~w,~w)~n', [KR,KC]),
    write('============================================'), nl.
check_terminal(Board, _, true) :-
    king_captured(Board), !,
    nl, write('============================================'), nl,
    write('  ATTACKERS WIN! The King has been captured!'), nl,
    write('============================================'), nl.
check_terminal(Board, Player, true) :-
    generate_all_moves(Board, Player, []), !,
    opposite_player(Player, Winner),
    nl, format('  ~w has NO moves left!~n', [Player]),
    format('  ~w WINS!~n', [Winner]), nl.
check_terminal(_, _, false).

% ============================================================
% human_turn(+Board, +Player, -NewBoard)
% ============================================================
human_turn(Board, Player, NewBoard) :-
    format('Enter move for ~w (FromRow FromCol ToRow ToCol): ', [Player]),
    catch(
        (read_term(FR,[]), read_term(FC,[]), read_term(TR,[]), read_term(TC,[])),
        _,
        (write('Invalid input. Try again.'), nl, human_turn(Board, Player, NewBoard))
    ),
    (   integer(FR), integer(FC), integer(TR), integer(TC),
        valid_move(Board, Player, (FR,FC), (TR,TC))
    ->  apply_move(Board, move(FR,FC,TR,TC), NewBoard, Captured),
        (Captured \= [] -> format('  Captured: ~w~n', [Captured]) ; true)
    ;   write('  Invalid move. Try again.'), nl,
        write('  Format: row col row col  (e.g.  5 1 5 4)'), nl,
        human_turn(Board, Player, NewBoard)
    ).

% ============================================================
% computer_turn(+Board, +Player, +Depth, -NewBoard)
% ============================================================
computer_turn(Board, Player, Depth, NewBoard) :-
    format('Computer (~w) is thinking...~n', [Player]),
    (   best_move(Board, Player, Depth, BestMove), BestMove \= none
    ->  BestMove = move(FR,FC,TR,TC),
        format('  Computer moves: (~w,~w) -> (~w,~w)~n', [FR,FC,TR,TC]),
        apply_move(Board, BestMove, NewBoard, Captured),
        (Captured \= [] -> format('  Captured: ~w~n', [Captured]) ; true)
    ;   generate_all_moves(Board, Player, [First|_]),
        First = move(FR,FC,TR,TC),
        format('  Computer moves (fallback): (~w,~w) -> (~w,~w)~n', [FR,FC,TR,TC]),
        apply_move(Board, First, NewBoard, _)
    ).

% ============================================================
opposite_player(attacker, defender).
opposite_player(defender, attacker).
