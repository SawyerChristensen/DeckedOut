| ID | Case | Input | Expected | Actual | Result |
|---|---|---|---|---|---|
| H01 | 29 hand | `5S 5H 5C JD + 5D` | 29 (15s 16, pairs 12, nobs 1) | 29 (15s 16, pairs 12, nobs 1) | PASS |
| H02 | 28: four 5s + ten | `5S 5H 5C 5D + 10H` | 28 (15s 16, pairs 12) | 28 (15s 16, pairs 12) | PASS |
| H03 | 28: 5-5-5-J + 5, jack off-suit | `5S 5H 5C JS + 5D` | 28 (15s 16, pairs 12) | 28 (15s 16, pairs 12) | PASS |
| H04 | 24: 4-4-5-6 + 6 | `4S 4H 5C 6D + 6S` | 24 (15s 8, pairs 4, runs 12) | 24 (15s 8, pairs 4, runs 12) | PASS |
| H05 | double run of 3: 3-3-4-5 + A | `3S 3H 4C 5D + AS` | 10 (15s 2, pairs 2, runs 6) | 10 (15s 2, pairs 2, runs 6) | PASS |
| H06 | double-double run 4-4-5-5 + 6 | `4S 4H 5C 5D + 6S` | 24 (15s 8, pairs 4, runs 12) | 24 (15s 8, pairs 4, runs 12) | PASS |
| H07 | double-double run 3-3-4-4 + 5 | `3S 3H 4C 4D + 5S` | 20 (15s 4, pairs 4, runs 12) | 20 (15s 4, pairs 4, runs 12) | PASS |
| H08 | triple run 3-3-3-4 + 5 | `3S 3H 3C 4D + 5S` | 21 (15s 6, pairs 6, runs 9) | 21 (15s 6, pairs 6, runs 9) | PASS |
| H09 | triple run, no 15s: 9-9-9-10 + J | `9S 9H 9C 10D + JS` | 15 (pairs 6, runs 9) | 15 (pairs 6, runs 9) | PASS |
| H10 | 23: 5-5-5-4 + 6 | `5S 5H 5C 4D + 6S` | 23 (15s 8, pairs 6, runs 9) | 23 (15s 8, pairs 6, runs 9) | PASS |
| H11 | run of 5 A-2-3-4 + 5 | `AS 2H 3C 4D + 5S` | 7 (15s 2, runs 5) | 7 (15s 2, runs 5) | PASS |
| H12 | double run of 4: 4-5-6-7 + 7 | `4S 5H 6C 7D + 7S` | 12 (15s 2, pairs 2, runs 8) | 12 (15s 2, pairs 2, runs 8) | PASS |
| H13 | zero hand (all even values) | `2S 4H 6C 8D + KS` | 0 | 0 | PASS |
| H14 | zero hand, no wrap K-A-2 | `KS AH 2C 7D + 9S` | 0 | 0 | PASS |
| H15 | 4-card flush in hand, off-suit starter | `2H 4H 6H 8H + KS` | 4 (flush 4) | 4 (flush 4) | PASS |
| H16 | 4-card flush in crib, off-suit starter | `2H 4H 6H 8H + KS [crib]` | 0 | 0 | PASS |
| H17 | 5-card flush in hand | `2H 4H 6H 8H + QH` | 5 (flush 5) | 5 (flush 5) | PASS |
| H18 | 5-card flush in crib | `2H 4H 6H 8H + QH [crib]` | 5 (flush 5) | 5 (flush 5) | PASS |
| H19 | 3 in hand + starter same suit is not a flush | `2H 4H 6H 8S + QH` | 0 | 0 | PASS |
| H20 | nobs in hand | `JC 2H 4S 6D + 8C` | 1 (nobs 1) | 1 (nobs 1) | PASS |
| H21 | nobs in crib | `JC 2H 4S 6D + 8C [crib]` | 1 (nobs 1) | 1 (nobs 1) | PASS |
| H22 | jack off starter suit: no nobs | `JC 2H 4S 6D + 8D` | 0 | 0 | PASS |
| H23 | starter jack is heels, not nobs | `2H 4S 6D 8C + JC` | 0 | 0 | PASS |
| H24 | 18: 5-J-Q-K + 5 w/ nobs | `5S JH QC KD + 5H` | 18 (15s 12, pairs 2, runs 3, nobs 1) | 18 (15s 12, pairs 2, runs 3, nobs 1) | PASS |
| H25 | 24: 3-3-3-3 + 9 | `3S 3H 3C 3D + 9S` | 24 (15s 12, pairs 12) | 24 (15s 12, pairs 12) | PASS |
| H26 | 24: 7-7-8-8 + 9 | `7S 7H 8C 8D + 9S` | 24 (15s 8, pairs 4, runs 12) | 24 (15s 8, pairs 4, runs 12) | PASS |
| H27 | run 5 + 5-flush + nobs (hand) | `9H 10H JH QH + KH` | 11 (runs 5, flush 5, nobs 1) | 11 (runs 5, flush 5, nobs 1) | PASS |
| H28 | run 5 + 5-flush + nobs (crib) | `9H 10H JH QH + KH [crib]` | 11 (runs 5, flush 5, nobs 1) | 11 (runs 5, flush 5, nobs 1) | PASS |
| H29 | 16: 5-5-J-J + K (10-cards pair by rank only) | `5S 5H JC JD + KS` | 16 (15s 12, pairs 4) | 16 (15s 12, pairs 4) | PASS |
| H30 | Q-K-A no wrap, J-Q-K run | `JS QH KC AD + 4H` | 9 (15s 6, runs 3) | 9 (15s 6, runs 3) | PASS |
| I01 | 29 hand: # fifteen items | `5S 5H 5C JD + 5D` | 8 | 8 | PASS |
| I02 | 29 hand: # pair items | `5S 5H 5C JD + 5D` | 6 | 6 | PASS |
| I03 | 29 hand: # nobs items | `5S 5H 5C JD + 5D` | 1 | 1 | PASS |
| I04 | double-double run: 4 run(3) items, 3 cards each | `4S 4H 5C 5D + 6S` | [3, 3, 3, 3] | [3, 3, 3, 3] | PASS |
| I05 | 5-flush item carries 5 cards | `2H 4H 6H 8H + QH [crib]` | 5 | 5 | PASS |
| I06 | pegging pair royal: one item w/ 3 cards | `[4S 4H 4C]` | [3] | [3] | PASS |
| E01 | heels: starter jack | `JC` | 2 | 2 | PASS |
| E02 | heels: starter queen | `QC` | 0 | 0 | PASS |
| E03 | heels: starter five | `5D` | 0 | 0 | PASS |
| E04 | countingValue A,5,9,10,J,Q,K | `AS 5S 9S 10S JS QS KS` | [1, 5, 9, 10, 10, 10, 10] | [1, 5, 9, 10, 10, 10, 10] | PASS |
| P01 | 5 then 10 = fifteen | `[5S 10H] count=15` | 2 (15 2) | 2 (15 2) | PASS |
| P02 | 5 then J = fifteen | `[5S JH] count=15` | 2 (15 2) | 2 (15 2) | PASS |
| P03 | pair | `[7S 7H] count=14` | 2 (pairs 2) | 2 (pairs 2) | PASS |
| P04 | pair royal | `[4S 4H 4C] count=12` | 6 (pairs 6) | 6 (pairs 6) | PASS |
| P05 | double pair royal | `[2S 2H 2C 2D] count=8` | 12 (pairs 12) | 12 (pairs 12) | PASS |
| P06 | pair royal making 15 | `[5S 5H 5C] count=15` | 8 (15 2, pairs 6) | 8 (15 2, pairs 6) | PASS |
| P07 | run of 3 out of order 4,6,5 (=15) | `[4S 6H 5C] count=15` | 5 (15 2, runs 3) | 5 (15 2, runs 3) | PASS |
| P08 | run of 3 out of order 2,4,3 | `[2S 4H 3C] count=9` | 3 (runs 3) | 3 (runs 3) | PASS |
| P09 | pair after 4: 4,5,5 | `[4S 5H 5C] count=14` | 2 (pairs 2) | 2 (pairs 2) | PASS |
| P10 | run broken by pair: 4,5,5,6 | `[4S 5H 5C 6D] count=20` | 0 | 0 | PASS |
| P11 | run of 3: 2,3,4 | `[2S 3H 4C] count=9` | 3 (runs 3) | 3 (runs 3) | PASS |
| P12 | run extended to 4: 2,3,4,5 | `[2S 3H 4C 5D] count=14` | 4 (runs 4) | 4 (runs 4) | PASS |
| P13 | run extended to 5: 2..6 | `[2S 3H 4C 5D 6S] count=20` | 5 (runs 5) | 5 (runs 5) | PASS |
| P14 | run of 6: 2..6 then A | `[2S 3H 4C 5D 6S AH] count=21` | 6 (runs 6) | 6 (runs 6) | PASS |
| P15 | run of 7: 3,4,5,6,7,A,2 | `[3S 4H 5C 6D 7S AH 2C] count=28` | 7 (runs 7) | 7 (runs 7) | PASS |
| P16 | run of 4 out of order: 4,3,6,5 | `[4S 3H 6C 5D] count=18` | 4 (runs 4) | 4 (runs 4) | PASS |
| P17 | run from last 3 after repeat: 3,4,5,3 (=15) | `[3S 4H 5C 3D] count=15` | 5 (15 2, runs 3) | 5 (15 2, runs 3) | PASS |
| P18 | run from last 3 after repeat: 2,3,2,4 | `[2S 3H 2C 4D] count=11` | 3 (runs 3) | 3 (runs 3) | PASS |
| P19 | 31 with pair: 9,8,7,7 | `[9S 8H 7C 7D] count=31` | 4 (31 2, pairs 2) | 4 (31 2, pairs 2) | PASS |
| P20 | 31 with pair royal: K,7,7,7 | `[KS 7H 7C 7D] count=31` | 8 (31 2, pairs 6) | 8 (31 2, pairs 6) | PASS |
| P21 | 31 with run: K,6,7,8 | `[KS 6H 7C 8D] count=31` | 5 (31 2, runs 3) | 5 (31 2, runs 3) | PASS |
| P22 | 31 with face run: A,10,J,Q | `[AS 10H JC QD] count=31` | 5 (31 2, runs 3) | 5 (31 2, runs 3) | PASS |
| P23 | 31 with double pair royal: K,Q,7,A,A,A,A | `[KS QH 7C AS AH AC AD] count=31` | 14 (31 2, pairs 12) | 14 (31 2, pairs 12) | PASS |
| P24 | 15 + pair: A,7,7 | `[AS 7H 7C] count=15` | 4 (15 2, pairs 2) | 4 (15 2, pairs 2) | PASS |
| P25 | nothing: K,9 | `[KS 9H] count=19` | 0 | 0 | PASS |
| P26 | pair does not skip a card: 7,8,7 | `[7S 8H 7C] count=22` | 0 | 0 | PASS |
| P27 | face run J,Q,K (30) | `[JS QH KC] count=30` | 3 (runs 3) | 3 (runs 3) | PASS |
| P28 | no wrap: K,A,2 | `[KS AH 2C] count=13` | 0 | 0 | PASS |
| P29 | run of 3 at tail of longer seq: 9,2,3,4 | `[9S 2H 3C 4D] count=18` | 3 (runs 3) | 3 (runs 3) | PASS |
| P30 | empty sequence | `[] count=0` | 0 | 0 | PASS |
| P31 | single card | `[5S] count=5` | 0 | 0 | PASS |
| P32 | run then pair: 3,4,5,5 | `[3S 4H 5C 5D] count=17` | 2 (pairs 2) | 2 (pairs 2) | PASS |
| P33 | 10 and J are not a pair | `[10S JH] count=20` | 0 | 0 | PASS |
| P34 | K and K are a pair | `[KS KH] count=20` | 2 (pairs 2) | 2 (pairs 2) | PASS |
| P35 | A,2,3,4,5 = 15 + run of 5 | `[AS 2H 3C 4D 5S] count=15` | 7 (15 2, runs 5) | 7 (15 2, runs 5) | PASS |
| P36 | bare 31: K,Q,J,A | `[KS QH JC AD] count=31` | 2 (31 2) | 2 (31 2) | PASS |
| P37 | run 3 then dup then run 4 reformed: 5,6,7,5,4? (6,7,5,4) | `[5S 6H 7C 5D 4S] count=27` | 4 (runs 4) | 4 (runs 4) | PASS |

Fixture cases: 77, passed: 77, failed: 0
