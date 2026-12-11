;; Original Christmas artwork for the IK+ Racket port.
;; Hat origins are brim centres in the unmirrored 80-pixel body raster.
;; Entries are (pose template x y clockwise-degrees [clear-rectangle ...]).
;; Clear rectangles use (x y width height) in the same body coordinates.
(christmas-art 1
  (hats
    (standard 10 7
     "......rrrrr......"
     "....rrRRRRrr....."
     "...rRRRRRRRRr...."
     "..rRRrrRRRRRRr..."
     "..rRr.rRRRRRRr..."
     ".wwg..rRRRRRRRr.."
     ".wwg..rRRRRRRRr.."
     "..g..wwwwwwwwwww."
     ".....wwwwwwwwwwg."
     "......ggggggggg..")
    (small 7 5
     "....rrrrr..."
     "...rRRRRRr.."
     "..rRrRRRRr.."
     ".ww..rRRRRr."
     ".wg..rRRRRr."
     "...wwwwwwww."
     "....ggggggg.")
    (sign 6 5
     "..rrrr......"
     ".rRRRRrr...."
     ".rRRRRRRr..."
     ".wgrRRRRRr.."
     ".wggwwwwwww."
     "...wwwwwwwg."
     "....gggggg.."))
  (poses
    (0 standard 21 45 0)
    (1 standard 18 45 0)
    (2 standard 15 45 0)
    (3 standard 15 45 0)
    (4 small 44 61 45)
    (5 standard 19 47 0)
    (6 standard 8 52 0)
    (7 standard 9 49 -15)
    (8 small 14 74 90)
    (9 small 20 79 60)
    (10 small 28 76 60)
    (11 small 54 72 35)
    (12 standard 15 45 0)
    (13 standard 10 46 0)
    (14 standard 9 50 -15)
    (15 standard 17 45 0)
    (16 standard 7 53 0)
    (17 standard 10 56 0)
    (18 standard 34 57 0)
    (19 standard 20 45 0)
    (20 standard 20 45 0)
    (21 standard 8 47 0)
    (22 standard 14 36 0)
    (23 standard 14 35 0)
    (24 standard 20 45 0)
    (25 standard 10 47 -42)
    (26 standard 26 45 0)
    (27 standard 36 46 14)
    (28 standard 23 52 18)
    (29 small 3 50 -52)
    (30 small 13 55 -125 (0 35 23 16))
    (31 small 20 66 125 (22 56 24 9))
    (32 standard 21 69 -20)
    (33 standard 16 60 0)
    (34 standard 24 56 0)
    (35 standard 20 45 0)
    (36 standard 21 45 0)
    (37 standard 21 48 0)
    (38 standard 20 58 10)
    (39 standard 22 62 12)
    (40 standard 7 40 -38)
    (41 standard 4 59 -78)
    (42 standard 4 75 -77)
    (43 small 4 89 -62)
    (44 standard 15 48 -35)
    (45 standard 27 55 -29)
    (46 standard 45 66 10)
    (47 small 54 88 -29)
    (48 standard 7 43 0)
    (49 standard 25 50 15)
    (50 standard 20 46 5)
    (51 standard 21 49 0)
    (52 standard 44 64 0)
    (53 small 50 86 -10 (57 82 13 9))
    (54 standard 19 61 8)
    (55 standard 22 60 0)
    (56 standard 15 65 8)
    (57 standard 5 76 -40)
    (58 standard 21 45 0)
    (59 standard 15 45 0)
    (60 standard 17 44 0)
    (61 standard 26 41 0)
    (62 standard 32 42 0)
    ;; The sign is foreground art on the same body raster.
    (63 sign 18 46 0 (0 22 56 21))
    (64 standard 21 45 0)
    (65 standard 17 49 0)
    (66 standard 29 40 0)
    (67 standard 35 30 0)
    (68 standard 35 33 0)
    (69 standard 14 23 0)
    (70 small 12 51 0)
    (71 small 12 51 0)
    (72 small 12 51 0)
    (73 none explosion)
    (74 none explosion)
    (75 none explosion)
    (76 none explosion)
    (77 none explosion)
    (78 none explosion)
    (79 none explosion)
    (80 none explosion)
    (81 none explosion)
    (82 small 12 51 0)
    (83 small 12 51 0)
    (84 small 12 51 0)
    (85 none empty)
    (86 none empty)
    (87 none empty)
    (88 none empty)
    (89 none empty)
    (90 none empty)
    (91 none empty)
    (92 none empty)
    (93 none empty)
    (94 none empty)
    (95 none empty))
  ;; One row per strand. Each point is a bulb (x y hue), left to right.
  (lights
    ((240 25 red) (248 29 amber) (257 32 green) (267 33 white)
     (277 33 red) (288 30 amber) (298 26 green) (309 25 white) (317 27 red))
    ((233 33 green) (242 39 white) (251 43 red) (263 48 amber)
     (275 50 green) (288 48 white) (302 43 red) (316 39 amber))
    ((252 49 amber) (265 55 green) (278 58 white) (289 58 red)
     (303 54 amber) (317 51 green))
    ((262 76 white) (268 80 red) (275 82 amber) (282 79 green)))
  ;; Narrow snow caps on the gate and stonework, above the shadow rows.
  (caps
    (124 22 9) (149 22 10) (179 22 13)
    (99 34 6) (104 33 11) (205 33 10) (213 34 6)
    (31 130 9) (49 130 9) (75 129 6)
    (223 130 8) (272 130 10) (298 130 9)))
