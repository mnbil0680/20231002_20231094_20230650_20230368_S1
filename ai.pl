% ============================================================
% ai.pl - Alpha-Beta Pruning AI for Hnefatafl  (Optimised v3)
% CS361: Artificial Intelligence - Cairo University
% ============================================================


:- module(ai, [
    189/4,
    difficulty_depth/2,
    evaluate_board/31
]).

:- use_module(board).
:- use_module(moves).
:- use_module(capture).
:- use_module(library(assoc)).

difficulty_depth(easy,   2).
difficulty_depth(medium, 3).
difficulty_depth(hard,   4).

win_value(100000).
loss_value(-100000).

beam_width(12).

% ============================================================
% Transposition table – fixed-size open-address hash array.
% Keys are atoms built as  tt_<Index>  (atomic, legal for nb_setval).
% Each slot stores: entry(FullHash, Score, Flag, Depth) | empty
%   Flag: 0=exact  1=lower-bound  2=upper-bound
% Collisions: last-write-wins (safe; only loses a cache hit).
% ============================================================

tt_buckets(16384).   % power-of-2

tt_clear :-
    tt_buckets(S),
    Mask is S - 1,
    forall(between(0, Mask, I),
           (atomic_list_concat([tt_, I], Key), nb_setval(Key, empty))).

tt_slot(Hash, Key) :-
    tt_buckets(S),
    Mask is S - 1,
    Idx is Hash /\ Mask,
    atomic_list_concat([tt_, Idx], Key).

tt_get(Hash, Score, Flag, Depth) :-
    tt_slot(Hash, Key),
    nb_getval(Key, entry(Hash, Score, Flag, Depth)).  % fails if slot empty or different hash

tt_put(Hash, Score, Flag, Depth) :-
    tt_slot(Hash, Key),
    nb_setval(Key, entry(Hash, Score, Flag, Depth)).

tt_apply(0, Score, _,     _,    Score).
tt_apply(1, Score, _,     Beta, Score) :- Score >= Beta.
tt_apply(2, Score, Alpha, _,    Score) :- Score =< Alpha.

% ============================================================
% Board hashing
% ============================================================

piece_code(0, 0).  piece_code(a, 1).  piece_code(d, 2).  piece_code(k, 3).
player_code(attacker, 0).  player_code(defender, 1).

board_hash(Board, Player, Hash) :-
    player_code(Player, PC),
    hash_rows(Board, 5381, H1),
    Hash is (H1 * 5 + PC) /\ 0x7fffffff.

hash_rows([], H, H).
hash_rows([R|Rs], A, H) :- hash_row(R, A, A1), hash_rows(Rs, A1, H).

hash_row([], H, H).
hash_row([C|Cs], A, H) :-
    piece_code(C, Code),
    A1 is ((A << 5) + A) xor Code,
    hash_row(Cs, A1, H).

% ============================================================
% best_move(+Board, +Player, +Depth, -BestMove)
% ============================================================
best_move(Board, Player, Depth, BestMove) :-
    tt_clear,
    generate_all_moves(Board, Player, RawMoves),
    RawMoves \= [],
    ordered_moves(Board, Player, RawMoves, Moves),
    win_value(Inf), NegInf is -Inf,
    (Player = attacker ->
        ab_max(Board, Player, Depth, NegInf, Inf, Moves, _, BestMove)
    ;
        ab_min(Board, Player, Depth, NegInf, Inf, Moves, _, BestMove)
    ).

% ============================================================
% Move ordering
% ============================================================
ordered_moves(Board, Player, Moves, Ordered) :-
    maplist(move_score(Board, Player), Moves, Scored),
    pairs_keys_values(Pairs, Scored, Moves),
    sort(0, @>=, Pairs, Sorted),
    pairs_values(Sorted, All),
    beam_width(BW),
    (length(All, Len), Len > BW ->
        length(Ordered, BW), append(Ordered, _, All)
    ;
        Ordered = All
    ).

move_score(Board, Player, move(FR, FC, TR, TC), Score) :-
    get_cell(Board, FR, FC, Piece),
    opposite_player(Player, Opp),
    adj_enemy_count(Board, Opp, TR, TC, NCap),
    CapScore is NCap * 100,
    (Player = defender, Piece = k ->
        corners_min_dist(TR, TC, D),
        PosScore is -D * 10
    ; Player = attacker ->
        find_king(Board, KR, KC),
        PosScore is -(abs(TR-KR) + abs(TC-KC))
    ;
        PosScore = 0
    ),
    Score is CapScore + PosScore.

adj_enemy_count(Board, Opp, R, C, Count) :-
    board_size(N),
    adj_one(Board, Opp, R, C, N, -1,  0, N1),
    adj_one(Board, Opp, R, C, N,  1,  0, N2),
    adj_one(Board, Opp, R, C, N,  0, -1, N3),
    adj_one(Board, Opp, R, C, N,  0,  1, N4),
    Count is N1+N2+N3+N4.

adj_one(Board, Opp, R, C, N, DR, DC, 1) :-
    NR is R+DR, NC is C+DC,
    between(1,N,NR), between(1,N,NC),
    get_cell(Board,NR,NC,P), piece_belongs_to(P,Opp), !.
adj_one(_, _, _, _, _, _, _, 0).

% ============================================================
% Alpha-Beta maximising
% ============================================================
ab_max(_, _, _, Alpha, _, [], Alpha, none).
ab_max(Board, Player, Depth, Alpha, Beta, [Move|Rest], BestScore, BestMove) :-
    apply_move(Board, Move, NewBoard, _),
    opposite_player(Player, Opp),
    ab_value(NewBoard, Opp, Depth, Alpha, Beta, Score),
    (Score > Alpha -> Alpha1 = Score, Best1 = Move ; Alpha1 = Alpha, Best1 = none),
    (Alpha1 >= Beta ->
        BestScore = Alpha1, BestMove = Best1
    ;
        ab_max(Board, Player, Depth, Alpha1, Beta, Rest, S2, M2),
        (S2 > Alpha1 -> BestScore=S2, BestMove=M2 ; BestScore=Alpha1, BestMove=Best1)
    ).

% ============================================================
% Alpha-Beta minimising
% ============================================================
ab_min(_, _, _, _, Beta, [], Beta, none).
ab_min(Board, Player, Depth, Alpha, Beta, [Move|Rest], BestScore, BestMove) :-
    apply_move(Board, Move, NewBoard, _),
    opposite_player(Player, Opp),
    ab_value(NewBoard, Opp, Depth, Alpha, Beta, Score),
    (Score < Beta -> Beta1 = Score, Best1 = Move ; Beta1 = Beta, Best1 = none),
    (Alpha >= Beta1 ->
        BestScore = Beta1, BestMove = Best1
    ;
        ab_min(Board, Player, Depth, Alpha, Beta1, Rest, S2, M2),
        (S2 < Beta1 -> BestScore=S2, BestMove=M2 ; BestScore=Beta1, BestMove=Best1)
    ).

% ============================================================
% ab_value
% ============================================================
ab_value(Board, _Player, 0, _A, _B, Score) :- !,
    evaluate_board(Board, attacker, Score).

ab_value(Board, _Player, _, _A, _B, Score) :-
    find_king(Board, KR, KC), is_corner(KR, KC), !,
    loss_value(Score).

ab_value(Board, _Player, _, _A, _B, Score) :-
    king_captured(Board), !,
    win_value(Score).

ab_value(Board, Player, Depth, Alpha, Beta, Score) :-
    board_hash(Board, Player, Hash),
    tt_get(Hash, CachedScore, Flag, CachedDepth),
    CachedDepth >= Depth,
    tt_apply(Flag, CachedScore, Alpha, Beta, Score), !.

ab_value(Board, Player, Depth, Alpha, Beta, Score) :-
    board_hash(Board, Player, Hash),
    generate_all_moves(Board, Player, RawMoves),
    (   RawMoves = []
    ->  (Player = attacker -> loss_value(Score) ; win_value(Score)),
        tt_put(Hash, Score, 0, Depth)
    ;   ordered_moves(Board, Player, RawMoves, Moves),
        Depth1 is Depth - 1,
        opposite_player(Player, Opp),
        (Player = attacker ->
            ab_max(Board, Opp, Depth1, Alpha, Beta, Moves, Score, _)
        ;
            ab_min(Board, Opp, Depth1, Alpha, Beta, Moves, Score, _)
        ),
        (Score =< Alpha -> Flag = 2 ; Score >= Beta -> Flag = 1 ; Flag = 0),
        tt_put(Hash, Score, Flag, Depth)
    ).

% ============================================================
opposite_player(attacker, defender).
opposite_player(defender, attacker).

% ============================================================
% evaluate_board
% ============================================================
evaluate_board(Board, _Persp, Score) :-
    (   find_king(Board, KR, KC), is_corner(KR, KC) -> loss_value(Score)
    ;   king_captured(Board)                         -> win_value(Score)
    ;   eval_heuristic(Board, Score)
    ).

eval_heuristic(Board, Score) :-
    find_king(Board, KR, KC),
    corners_min_dist(KR, KC, MinDist),
    DistScore is MinDist * 15,
    count_pieces(Board, NA, ND),
    MatScore is (NA - ND*2) * 10,
    count_adj_4(Board, KR, KC, a, AdjA),
    ExpScore is AdjA * 25,
    count_adj_4(Board, KR, KC, 0, KMob),
    MobScore is -KMob * 8,
    atk_proximity_fast(Board, KR, KC, ProxScore),
    Score is DistScore + MatScore + ExpScore + MobScore + ProxScore.

count_adj_4(Board, R, C, T, Count) :-
    board_size(N),
    cell_match(Board, R, C, N, -1,  0, T, N1),
    cell_match(Board, R, C, N,  1,  0, T, N2),
    cell_match(Board, R, C, N,  0, -1, T, N3),
    cell_match(Board, R, C, N,  0,  1, T, N4),
    Count is N1+N2+N3+N4.

cell_match(Board, R, C, N, DR, DC, T, 1) :-
    NR is R+DR, NC is C+DC,
    between(1,N,NR), between(1,N,NC),
    get_cell(Board,NR,NC,T), !.
cell_match(_, _, _, _, _, _, _, 0).

count_pieces(Board, NA, ND) :-
    count_pieces_rows(Board, 0, 0, NA, ND).

count_pieces_rows([], A, D, A, D).
count_pieces_rows([Row|Rows], A0, D0, A, D) :-
    count_pieces_row(Row, A0, D0, A1, D1),
    count_pieces_rows(Rows, A1, D1, A, D).

count_pieces_row([], A, D, A, D).
count_pieces_row([Cell|Cells], A0, D0, A, D) :-
    (Cell = a -> A1 is A0+1, D1 = D0
    ; Cell = d -> D1 is D0+1, A1 = A0
    ; Cell = k -> D1 is D0+1, A1 = A0
    ; A1 = A0, D1 = D0
    ),
    count_pieces_row(Cells, A1, D1, A, D).

corners_min_dist(R, C, D) :-
    D1 is abs(R-1)+abs(C-1), D2 is abs(R-1)+abs(C-9),
    D3 is abs(R-9)+abs(C-1), D4 is abs(R-9)+abs(C-9),
    D is min(D1, min(D2, min(D3, D4))).

atk_proximity_fast(Board, KR, KC, Score) :-
    atk_prox_rows(Board, 1, KR, KC, 0, Score).

atk_prox_rows([], _, _, _, S, S).
atk_prox_rows([Row|Rows], R, KR, KC, S0, S) :-
    atk_prox_row(Row, R, 1, KR, KC, S0, S1),
    R1 is R+1,
    atk_prox_rows(Rows, R1, KR, KC, S1, S).

atk_prox_row([], _, _, _, _, S, S).
atk_prox_row([Cell|Cells], R, C, KR, KC, S0, S) :-
    (Cell = a ->
        D is abs(KR-R)+abs(KC-C),
        (D =:= 0 -> V=0 ; V is 5 // D),
        S1 is S0+V
    ; S1 = S0
    ),
    C1 is C+1,
    atk_prox_row(Cells, R, C1, KR, KC, S1, S).
