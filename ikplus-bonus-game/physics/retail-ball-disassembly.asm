; IK+ AMIGA ORIGINAL-RETAIL BALL BONUS ROUTINES
; Original image SHA1: 87e53039e2330e6fc626e9938555745be88e71e6
; Runtime LOAD_BASE=$0600; image offset = runtime address-$0600
; COMMENTS BELOW ARE REVERSE-ENGINEERING ANNOTATIONS, NOT ORIGINAL SYMBOLS
; See ANNOTATED.md for the state structure and verified interpretation.


; ---- PAL_VBL_HANDLER ----
; Runtime: $00F8E-$0120C
$00F8E: 48e7fffe               movem.l     d0-d7/a0-a6, -(a7)  ; VBL interrupt entry; acknowledges interrupt bit $20
$00F92: 33fc002000dff09c       move.w      #$20, $dff09c.l
$00F9A: 46fc2200               move.w      #$2200, sr
$00F9E: 4279000015d8           clr.w       $15d8.l
$00FA4: 11fc00010616           move.b      #$1, $616.w
$00FAA: 52380608               addq.b      #$1, $608.w  ; Advance master tick $608 on every handled VBL
$00FAE: 66000006               bne.w       $fb6
$00FB2: 52380862               addq.b      #$1, $862.w
$00FB6: 4a3807d1               tst.b       $7d1.w
$00FBA: 67000006               beq.w       $fc2
$00FBE: 533807d1               subq.b      #$1, $7d1.w
$00FC2: 4eb9000015e6           jsr         $15e6.l
$00FC8: 4eb90000133c           jsr         $133c.l
$00FCE: 4eb80ef4               jsr         $ef4.w
$00FD2: 21f806340644           move.l      $634.w, $644.w
$00FD8: 4eb80ec4               jsr         $ec4.w
$00FDC: 4eb900001a48           jsr         $1a48.l
$00FE2: 4a780618               tst.w       $618.w
$00FE6: 67000026               beq.w       $100e
$00FEA: 23fc00000e7400dff080   move.l      #$e74, $dff080.l
$00FF4: 4a7900dff088           tst.w       $dff088.l
$00FFA: 4cf900ff00002a1a       movem.l     $2a1a.l, d0-d7
$01002: 48f900ff00dff180       movem.l     d0-d7, $dff180.l
$0100A: 600001f2               bra.w       $11fe
$0100E: 4e71                   nop         
$01010: 4a78094c               tst.w       $94c.w
$01014: 6700001a               beq.w       $1030
$01018: 4eb90000667a           jsr         $667a.l
$0101E: 4a78094c               tst.w       $94c.w
$01022: 66000028               bne.w       $104c
$01026: 2f780648003e           move.l      $648.w, $3e(a7)
$0102C: 6000001e               bra.w       $104c
$01030: 4eb90000667a           jsr         $667a.l
$01036: 4a78094c               tst.w       $94c.w
$0103A: 67000010               beq.w       $104c
$0103E: 21ef003e0648           move.l      $3e(a7), $648.w
$01044: 2f7c00000f8a003e       move.l      #$f8a, $3e(a7)
$0104C: 4e71                   nop         
$0104E: 4a380939               tst.b       $939.w
$01052: 67000050               beq.w       $10a4
$01056: 0c3800080678           cmpi.b      #$8, $678.w
$0105C: 6600002c               bne.w       $108a
$01060: 23fc00000e7400dff080   move.l      #$e74, $dff080.l
$0106A: 4a7900dff088           tst.w       $dff088.l
$01070: 4cf900ff00002a1a       movem.l     $2a1a.l, d0-d7
$01078: 48f900ff00dff180       movem.l     d0-d7, $dff180.l
$01080: 31fc00010618           move.w      #$1, $618.w
$01086: 60000004               bra.w       $108c
$0108A: 4e71                   nop         
$0108C: 11fc00000616           move.b      #$0, $616.w
$01092: 2e7c00000500           movea.l     #$500, a7
$01098: 2f3c00000ad4           move.l      #$ad4, -(a7)
$0109E: 3f3c2000               move.w      #$2000, -(a7)
$010A2: 4e73                   rte         
$010A4: 0c3800080678           cmpi.b      #$8, $678.w
$010AA: 6600001c               bne.w       $10c8
$010AE: 23fc00000e7400dff080   move.l      #$e74, $dff080.l
$010B8: 4a7900dff088           tst.w       $dff088.l
$010BE: 4eb90000120c           jsr         $120c.l
$010C4: 60000138               bra.w       $11fe
$010C8: 4e71                   nop         
$010CA: 4a780618               tst.w       $618.w
$010CE: 6600012e               bne.w       $11fe
$010D2: 23fc00000bf000dff080   move.l      #$bf0, $dff080.l
$010DC: 4e71                   nop         
$010DE: 4a78094c               tst.w       $94c.w
$010E2: 6600011a               bne.w       $11fe
$010E6: 4a3808f5               tst.b       $8f5.w
$010EA: 67000006               beq.w       $10f2
$010EE: 533808f5               subq.b      #$1, $8f5.w
$010F2: 5238082e               addq.b      #$1, $82e.w
$010F6: 523807e0               addq.b      #$1, $7e0.w
$010FA: 5238085c               addq.b      #$1, $85c.w
$010FE: 41f808bb               lea.l       $8bb.w, a0
$01102: 323c0002               move.w      #$2, d1
$01106: 4a10                   tst.b       (a0)
$01108: 67000004               beq.w       $110e
$0110C: 5310                   subq.b      #$1, (a0)
$0110E: 4a280003               tst.b       $3(a0)
$01112: 67000008               beq.w       $111c
$01116: 53280003               subq.b      #$1, $3(a0)
$0111A: 600c                   bra.b       $1128
$0111C: 4a28fddd               tst.b       -$223(a0)
$01120: 67000006               beq.w       $1128
$01124: 5328fddd               subq.b      #$1, -$223(a0)
$01128: 41e80001               lea.l       $1(a0), a0
$0112C: 51c9ffd8               dbra        d1, $1106
$01130: 4241                   clr.w       d1
$01132: 4a3806a2               tst.b       $6a2.w
$01136: 67000006               beq.w       $113e
$0113A: 533806a2               subq.b      #$1, $6a2.w
$0113E: 4a3806a3               tst.b       $6a3.w
$01142: 67000006               beq.w       $114a
$01146: 533806a3               subq.b      #$1, $6a3.w
$0114A: 4a38086e               tst.b       $86e.w
$0114E: 67000016               beq.w       $1166
$01152: 5338086e               subq.b      #$1, $86e.w
$01156: 6600000e               bne.w       $1166
$0115A: 4241                   clr.w       d1
$0115C: 1238086f               move.b      $86f.w, d1
$01160: 4eb90000159a           jsr         $159a.l
$01166: 4eb900018952           jsr         $18952.l
$0116C: 4eb90000a4d0           jsr         $a4d0.l
$01172: 0c38002607df           cmpi.b      #$26, $7df.w
$01178: 6600001a               bne.w       $1194
$0117C: 41f8fe4a               lea.l       $fe4a.w, a0
$01180: 4a6807d0               tst.w       $7d0(a0)
$01184: 6700000e               beq.w       $1194
$01188: 31fc00c80952           move.w      #$c8, $952.w
$0118E: 31fc00180954           move.w      #$18, $954.w
$01194: 4e71                   nop         
$01196: 12380608               move.b      $608.w, d1
$0119A: 02410003               andi.w      #$3, d1
$0119E: 66000008               bne.w       $11a8
$011A2: 4eb900006c8c           jsr         $6c8c.l
$011A8: 4e71                   nop         
$011AA: 4e71                   nop         
$011AC: 4eb90000ba8e           jsr         $ba8e.l  ; Call projectile update once per active bonus-stage VBL
$011B2: 4eb90000c930           jsr         $c930.l
$011B8: 10380678               move.b      $678.w, d0
$011BC: 0c000001               cmpi.b      #$1, d0
$011C0: 6600003a               bne.w       $11fc
$011C4: 103807fc               move.b      $7fc.w, d0
$011C8: 0c00001c               cmpi.b      #$1c, d0
$011CC: 6700002e               beq.w       $11fc
$011D0: 4a780952               tst.w       $952.w
$011D4: 67000006               beq.w       $11dc
$011D8: 53780952               subq.w      #$1, $952.w
$011DC: 5338083f               subq.b      #$1, $83f.w
$011E0: 6600001a               bne.w       $11fc
$011E4: 103807df               move.b      $7df.w, d0
$011E8: 67000012               beq.w       $11fc
$011EC: 363c0001               move.w      #$1, d3
$011F0: 8103                   sbcd.b      d3, d0
$011F2: 11c007df               move.b      d0, $7df.w
$011F6: 11fc0032083f           move.b      #$32, $83f.w
$011FC: 4e71                   nop         
$011FE: 4e71                   nop         
$01200: 4cdf7fff               movem.l     (a7)+, d0-d7/a0-a6
$01204: 11fc00000616           move.b      #$0, $616.w
$0120A: 4e73                   rte           ; Return from interrupt

; ---- RNG_MUTABLE_WORDS ----
; Runtime: $07856-$0785C
rng_state_words:  ; mutable word A, B, C; initially zero
    dc.w $0000, $0000, $0000

; ---- RETAIL_RANDOM_BYTE_ROUTINE ----
; Runtime: $0785C-$078BA
$0785C: 4eb90000786a           jsr         $786a.l  ; Return low byte from original $786A random arithmetic
$07862: 0280000000ff           andi.l      #$ff, d0
$07868: 4e75                   rts         
$0786A: 48e71080               movem.l     d3/a0, -(a7)  ; Mutates three 16-bit state words inside the writable loaded image
$0786E: 5278092e               addq.w      #$1, $92e.w  ; Increment 16-bit random-call counter $92E
$07872: 067801b17856           addi.w      #$1b1, $7856.w  ; State A += $01B1 at $7856
$07878: 0678023b7858           addi.w      #$23b, $7858.w  ; State B += $023B at $7858
$0787E: 067802b3785a           addi.w      #$2b3, $785a.w  ; State C += $02B3 at $785A
$07884: 4280                   clr.l       d0
$07886: 3038092e               move.w      $92e.w, d0
$0788A: 41f8785c               lea.l       $785c.w, a0
$0788E: 10300000               move.b      (a0, d0.w), d0  ; Read byte at $785C + call counter
$07892: d0380608               add.b       $608.w, d0
$07896: 16300064               move.b      $64(a0, d0.w), d3  ; Read second byte indexed by the retained upper D0 byte
$0789A: b700                   eor.b       d3, d0
$0789C: 9038092e               sub.b       $92e.w, d0
$078A0: c0f87856               mulu.w      $7856.w, d0  ; Unsigned multiply by state A
$078A4: d0787858               add.w       $7858.w, d0
$078A8: 3638785a               move.w      $785a.w, d3
$078AC: b740                   eor.w       d3, d0  ; XOR result with state C
$078AE: 02800000ffff           andi.l      #$ffff, d0
$078B4: 4cdf0108               movem.l     (a7)+, d3/a0
$078B8: 4e75                   rts         

; ---- SHIELD_BONUS_ENTRY ----
; Runtime: $0B706-$0B93E
$0B706: 4240                   clr.w       d0  ; Shield-and-ball bonus stage entry (WHDLoad patch anchor)
$0B708: 4241                   clr.w       d1
$0B70A: 4242                   clr.w       d2
$0B70C: 4238069f               clr.b       $69f.w
$0B710: 423808de               clr.b       $8de.w
$0B714: 4eb90000b8fe           jsr         $b8fe.l
$0B71A: 4eb9000096e0           jsr         $96e0.l
$0B720: 33fc0001000096dc       move.w      #$1, $96dc.l
$0B728: 33fc0001000096de       move.w      #$1, $96de.l
$0B730: 11fc00010679           move.b      #$1, $679.w
$0B736: 11fc0001067a           move.b      #$1, $67a.w
$0B73C: 41f8077a               lea.l       $77a.w, a0
$0B740: 3e3c0004               move.w      #$4, d7
$0B744: 4298                   clr.l       (a0)+
$0B746: 51cffffc               dbra        d7, $b744
$0B74A: 14380679               move.b      $679.w, d2
$0B74E: 41f80609               lea.l       $609.w, a0
$0B752: 10302000               move.b      (a0, d2.w), d0
$0B756: 67000154               beq.w       $b8ac
$0B75A: 103c0014               move.b      #$14, d0
$0B75E: 41f808f6               lea.l       $8f6.w, a0
$0B762: 11802000               move.b      d0, (a0, d2.w)
$0B766: 323c0004               move.w      #$4, d1
$0B76A: 4eb90000ba02           jsr         $ba02.l
$0B770: 423808de               clr.b       $8de.w
$0B774: 11fc000108dd           move.b      #$1, $8dd.w
$0B77A: 4241                   clr.w       d1
$0B77C: 4240                   clr.w       d0
$0B77E: 11c008d4               move.b      d0, $8d4.w
$0B782: 11c0069c               move.b      d0, $69c.w
$0B786: 11c0069d               move.b      d0, $69d.w
$0B78A: 11c008d8               move.b      d0, $8d8.w
$0B78E: 11c006a5               move.b      d0, $6a5.w
$0B792: 11fc008008d3           move.b      #$80, $8d3.w  ; Initial projectile travel-speed fraction = $80 (0.5 internal units/tick)
$0B798: 11fc000c08df           move.b      #$c, $8df.w  ; Initial gravity increment = $0C/256 per tick
$0B79E: 12380679               move.b      $679.w, d1
$0B7A2: 103c0003               move.b      #$3, d0
$0B7A6: 11c008da               move.b      d0, $8da.w
$0B7AA: 41f807f3               lea.l       $7f3.w, a0
$0B7AE: 11801000               move.b      d0, (a0, d1.w)
$0B7B2: 4eb90000c3ec           jsr         $c3ec.l
$0B7B8: 11fc0001070f           move.b      #$1, $70f.w
$0B7BE: 11fc00730723           move.b      #$73, $723.w
$0B7C4: 11fc000106a6           move.b      #$1, $6a6.w
$0B7CA: 11fc00160691           move.b      #$16, $691.w
$0B7D0: 11fc006407d1           move.b      #$64, $7d1.w
$0B7D6: 4eb90000b93e           jsr         $b93e.l
$0B7DC: 4eb9000096e0           jsr         $96e0.l
$0B7E2: 11fc000108de           move.b      #$1, $8de.w
$0B7E8: 11fc0001069f           move.b      #$1, $69f.w
$0B7EE: 11fc00ff0691           move.b      #$ff, $691.w
$0B7F4: 4eb90000b93e           jsr         $b93e.l
$0B7FA: 103806a5               move.b      $6a5.w, d0
$0B7FE: 6600004c               bne.w       $b84c
$0B802: 1038069d               move.b      $69d.w, d0
$0B806: 67ec                   beq.b       $b7f4
$0B808: 1038069e               move.b      $69e.w, d0
$0B80C: 66e6                   bne.b       $b7f4
$0B80E: 11c007d5               move.b      d0, $7d5.w
$0B812: 303c0050               move.w      #$50, d0
$0B816: 11c0084c               move.b      d0, $84c.w
$0B81A: 11c0083c               move.b      d0, $83c.w
$0B81E: 4eb87d44               jsr         $7d44.w
$0B822: 11fc006407d1           move.b      #$64, $7d1.w
$0B828: 11fc00150691           move.b      #$15, $691.w
$0B82E: 4eb90000b93e           jsr         $b93e.l
$0B834: 11fc00ff0691           move.b      #$ff, $691.w
$0B83A: 11fc003207d1           move.b      #$32, $7d1.w
$0B840: 4eb90000b93e           jsr         $b93e.l
$0B846: 4ef90000b8ac           jmp         $b8ac.l
$0B84C: 14380679               move.b      $679.w, d2
$0B850: 41f80814               lea.l       $814.w, a0
$0B854: 42302000               clr.b       (a0, d2.w)
$0B858: 41f8080b               lea.l       $80b.w, a0
$0B85C: 11bc00012000           move.b      #$1, (a0, d2.w)
$0B862: 103808d8               move.b      $8d8.w, d0
$0B866: 41f807f3               lea.l       $7f3.w, a0
$0B86A: 11802000               move.b      d0, (a0, d2.w)
$0B86E: 4eb900009830           jsr         $9830.l
$0B874: 4240                   clr.w       d0
$0B876: 4241                   clr.w       d1
$0B878: 4242                   clr.w       d2
$0B87A: 14380679               move.b      $679.w, d2
$0B87E: 41f80814               lea.l       $814.w, a0
$0B882: 4a302000               tst.b       (a0, d2.w)
$0B886: 66000008               bne.w       $b890
$0B88A: 4eb9000098f8           jsr         $98f8.l
$0B890: 4eb90000ba5a           jsr         $ba5a.l
$0B896: 423807d1               clr.b       $7d1.w
$0B89A: 11fc0014082e           move.b      #$14, $82e.w
$0B8A0: 4eb90000b93e           jsr         $b93e.l
$0B8A6: 1038069e               move.b      $69e.w, d0
$0B8AA: 66c8                   bne.b       $b874
$0B8AC: 12380679               move.b      $679.w, d1
$0B8B0: 5301                   subq.b      #$1, d1
$0B8B2: 6b000010               bmi.w       $b8c4
$0B8B6: 11c10679               move.b      d1, $679.w
$0B8BA: 11c1067a               move.b      d1, $67a.w
$0B8BE: 4ef90000b74a           jmp         $b74a.l
$0B8C4: 323c0028               move.w      #$28, d1
$0B8C8: 4eb8773c               jsr         $773c.w
$0B8CC: 4eb90000b8fe           jsr         $b8fe.l
$0B8D2: 4eb90000adce           jsr         $adce.l
$0B8D8: 4279000096dc           clr.w       $96dc.l
$0B8DE: 4279000096de           clr.w       $96de.l
$0B8E4: 4eb9000096e0           jsr         $96e0.l
$0B8EA: 4238069f               clr.b       $69f.w
$0B8EE: 323c0001               move.w      #$1, d1
$0B8F2: 4eb8773c               jsr         $773c.w
$0B8F6: 11fc00010678           move.b      #$1, $678.w
$0B8FC: 4e75                   rts         
$0B8FE: 303c0057               move.w      #$57, d0
$0B902: 11c0067d               move.b      d0, $67d.w
$0B906: 11c0067e               move.b      d0, $67e.w
$0B90A: 11c0067f               move.b      d0, $67f.w
$0B90E: 11fc00880680           move.b      #$88, $680.w
$0B914: 11fc00880681           move.b      #$88, $681.w
$0B91A: 11fc00880682           move.b      #$88, $682.w
$0B920: 423806a6               clr.b       $6a6.w
$0B924: 11fc00ff0691           move.b      #$ff, $691.w
$0B92A: 11fc000007d1           move.b      #$0, $7d1.w
$0B930: 4eb90000b93e           jsr         $b93e.l
$0B936: 4eb90000b93e           jsr         $b93e.l
$0B93C: 4e75                   rts         

; ---- BONUS_FRAME_SERVICE ----
; Runtime: $0B93E-$0BA02
$0B93E: 4eb90000ae4a           jsr         $ae4a.l  ; Per-frame service: rendering, animation, delays
$0B944: 4eb87e32               jsr         $7e32.w
$0B948: 4eb90000c3ec           jsr         $c3ec.l
$0B94E: 4eb900009376           jsr         $9376.l
$0B954: 4eb90000b97a           jsr         $b97a.l
$0B95A: 4a380873               tst.b       $873.w
$0B95E: 67000008               beq.w       $b968
$0B962: 4eb90000b00a           jsr         $b00a.l
$0B968: 11fc0014082e           move.b      #$14, $82e.w
$0B96E: 4eb865a6               jsr         $65a6.w
$0B972: 4a3807d1               tst.b       $7d1.w
$0B976: 66c6                   bne.b       $b93e
$0B978: 4e75                   rts         
$0B97A: 4a3806a6               tst.b       $6a6.w
$0B97E: 67000080               beq.w       $ba00
$0B982: 4a38070f               tst.b       $70f.w
$0B986: 67000078               beq.w       $ba00
$0B98A: 303c0001               move.w      #$1, d0
$0B98E: 22780638               movea.l     $638.w, a1
$0B992: 4241                   clr.w       d1
$0B994: 4242                   clr.w       d2
$0B996: 123806f1               move.b      $6f1.w, d1
$0B99A: 183806e7               move.b      $6e7.w, d4
$0B99E: e314                   roxl.b      #$1, d4
$0B9A0: e351                   roxl.w      #$1, d1
$0B9A2: 143806c9               move.b      $6c9.w, d2
$0B9A6: 06420060               addi.w      #$60, d2
$0B9AA: 3c3c0017               move.w      #$17, d6
$0B9AE: 207c000225b4           movea.l     #$225b4, a0
$0B9B4: 4a3808dd               tst.b       $8dd.w
$0B9B8: 67000026               beq.w       $b9e0
$0B9BC: 207c000225b6           movea.l     #$225b6, a0
$0B9C2: 0c38000208dd           cmpi.b      #$2, $8dd.w
$0B9C8: 67000016               beq.w       $b9e0
$0B9CC: 207c000225b8           movea.l     #$225b8, a0
$0B9D2: 4a780948               tst.w       $948.w
$0B9D6: 67000008               beq.w       $b9e0
$0B9DA: 207c0002399c           movea.l     #$2399c, a0
$0B9E0: 9bcd                   suba.l      a5, a5
$0B9E2: 4eb90001bafe           jsr         $1bafe.l
$0B9E8: 0c38000108dd           cmpi.b      #$1, $8dd.w
$0B9EE: 66000010               bne.w       $ba00
$0B9F2: 06410010               addi.w      #$10, d1
$0B9F6: 41e80002               lea.l       $2(a0), a0
$0B9FA: 4eb90001bafe           jsr         $1bafe.l
$0BA00: 4e75                   rts         

; ---- BONUS_INIT_AND_STATE ----
; Runtime: $0BA02-$0BA5E
$0BA02: 4280                   clr.l       d0
$0BA04: 41f8070b               lea.l       $70b.w, a0
$0BA08: 11801000               move.b      d0, (a0, d1.w)
$0BA0C: 41f806f7               lea.l       $6f7.w, a0
$0BA10: 11801000               move.b      d0, (a0, d1.w)
$0BA14: 41f80701               lea.l       $701.w, a0
$0BA18: 11801000               move.b      d0, (a0, d1.w)
$0BA1C: 41f806d9               lea.l       $6d9.w, a0
$0BA20: 11801000               move.b      d0, (a0, d1.w)
$0BA24: 41f806cf               lea.l       $6cf.w, a0
$0BA28: 11801000               move.b      d0, (a0, d1.w)
$0BA2C: 41f80729               lea.l       $729.w, a0
$0BA30: 11801000               move.b      d0, (a0, d1.w)
$0BA34: 41f80715               lea.l       $715.w, a0
$0BA38: 11801000               move.b      d0, (a0, d1.w)
$0BA3C: 41f806ed               lea.l       $6ed.w, a0
$0BA40: 11801000               move.b      d0, (a0, d1.w)
$0BA44: 41f806c5               lea.l       $6c5.w, a0
$0BA48: 11801000               move.b      d0, (a0, d1.w)
$0BA4C: 41f806e3               lea.l       $6e3.w, a0
$0BA50: 11801000               move.b      d0, (a0, d1.w)
$0BA54: 51c9ffae               dbra        d1, $ba04
$0BA58: 4e75                   rts         
$0BA5A: 4241                   clr.w       d1
$0BA5C: 4242                   clr.w       d2

; ---- BALL_MAIN_DISPATCH ----
; Runtime: $0BA8E-$0BC5E
$0BA8E: 0c3800050678           cmpi.b      #$5, $678.w  ; Ball-only update, selected by game-state byte $678 == 5
$0BA94: 660001c6               bne.w       $bc5c
$0BA98: 4240                   clr.w       d0
$0BA9A: 4241                   clr.w       d1
$0BA9C: 4242                   clr.w       d2
$0BA9E: 1038069f               move.b      $69f.w, d0
$0BAA2: 66000008               bne.w       $baac
$0BAA6: 4ef90000bc5c           jmp         $bc5c.l
$0BAAC: 4eb90000c32c           jsr         $c32c.l  ; Pixel-mask collision pass (via $C32C)
$0BAB2: 4238069e               clr.b       $69e.w
$0BAB6: 11fc000406a1           move.b      #$4, $6a1.w
$0BABC: 4241                   clr.w       d1
$0BABE: 123806a1               move.b      $6a1.w, d1
$0BAC2: 41f8070b               lea.l       $70b.w, a0
$0BAC6: 10301000               move.b      (a0, d1.w), d0
$0BACA: 6700016e               beq.w       $bc3a
$0BACE: 0c010004               cmpi.b      #$4, d1
$0BAD2: 6c00015a               bge.w       $bc2e
$0BAD6: 5238069e               addq.b      #$1, $69e.w
$0BADA: 41f8070b               lea.l       $70b.w, a0
$0BADE: 10301000               move.b      (a0, d1.w), d0
$0BAE2: 02000002               andi.b      #$2, d0
$0BAE6: 66000062               bne.w       $bb4a
$0BAEA: 41f806b1               lea.l       $6b1.w, a0
$0BAEE: 4a301000               tst.b       (a0, d1.w)
$0BAF2: 6700005c               beq.w       $bb50
$0BAF6: 3401                   move.w      d1, d2  ; Shield deflection: play sound; reverse travel direction
$0BAF8: 3f01                   move.w      d1, -(a7)
$0BAFA: 323c000f               move.w      #$f, d1
$0BAFE: 43f80729               lea.l       $729.w, a1
$0BB02: 0c3100072000           cmpi.b      #$7, (a1, d2.w)
$0BB08: 66000006               bne.w       $bb10
$0BB0C: 323c000b               move.w      #$b, d1
$0BB10: 4eb8159a               jsr         $159a.w
$0BB14: 11fc001e06a2           move.b      #$1e, $6a2.w
$0BB1A: 321f                   move.w      (a7)+, d1
$0BB1C: 303c0013               move.w      #$13, d0  ; Mark deflected projectile ($13)
$0BB20: 41f8070b               lea.l       $70b.w, a0
$0BB24: 11801000               move.b      d0, (a0, d1.w)
$0BB28: 4eb90000beda           jsr         $beda.l
$0BB2E: 11fc0001083c           move.b      #$1, $83c.w
$0BB34: 1038067a               move.b      $67a.w, d0
$0BB38: 3f00                   move.w      d0, -(a7)
$0BB3A: 11f80679067a           move.b      $679.w, $67a.w
$0BB40: 4eb87e18               jsr         $7e18.w
$0BB44: 301f                   move.w      (a7)+, d0
$0BB46: 11c0067a               move.b      d0, $67a.w
$0BB4A: 4ef90000bc2e           jmp         $bc2e.l
$0BB50: 41f806a7               lea.l       $6a7.w, a0
$0BB54: 4a301000               tst.b       (a0, d1.w)
$0BB58: 670000d4               beq.w       $bc2e
$0BB5C: 4a3806a5               tst.b       $6a5.w
$0BB60: 6700002a               beq.w       $bb8c
$0BB64: 41f8070b               lea.l       $70b.w, a0
$0BB68: 10301000               move.b      (a0, d1.w), d0
$0BB6C: 00000010               ori.b       #$10, d0
$0BB70: 11801000               move.b      d0, (a0, d1.w)
$0BB74: 4eb90000beb2           jsr         $beb2.l
$0BB7A: 3f01                   move.w      d1, -(a7)
$0BB7C: 323c0003               move.w      #$3, d1
$0BB80: 4eb8159a               jsr         $159a.w
$0BB84: 321f                   move.w      (a7)+, d1
$0BB86: 4ef90000bc24           jmp         $bc24.l
$0BB8C: 11fc000106a5           move.b      #$1, $6a5.w  ; Fighter hit: terminate bonus round
$0BB92: 11fc00240719           move.b      #$24, $719.w
$0BB98: 11fc007f0723           move.b      #$7f, $723.w
$0BB9E: 3f01                   move.w      d1, -(a7)
$0BBA0: 323c0011               move.w      #$11, d1
$0BBA4: 4eb8159a               jsr         $159a.w
$0BBA8: 11fc003206a2           move.b      #$32, $6a2.w
$0BBAE: 11fc003206a3           move.b      #$32, $6a3.w
$0BBB4: 321f                   move.w      (a7)+, d1
$0BBB6: 4242                   clr.w       d2
$0BBB8: 14380679               move.b      $679.w, d2
$0BBBC: 41f80683               lea.l       $683.w, a0
$0BBC0: 14302000               move.b      (a0, d2.w), d2
$0BBC4: 41f90000bc60           lea.l       $bc60.l, a0
$0BBCA: 11f0200006fb           move.b      (a0, d2.w), $6fb.w
$0BBD0: 41f90000bc62           lea.l       $bc62.l, a0
$0BBD6: 11f020000705           move.b      (a0, d2.w), $705.w
$0BBDC: 11fc00ff06dd           move.b      #$ff, $6dd.w
$0BBE2: 11fc00c006d3           move.b      #$c0, $6d3.w
$0BBE8: 41f806d9               lea.l       $6d9.w, a0
$0BBEC: 42301000               clr.b       (a0, d1.w)
$0BBF0: 41f806cf               lea.l       $6cf.w, a0
$0BBF4: 42301000               clr.b       (a0, d1.w)
$0BBF8: 41f806f7               lea.l       $6f7.w, a0
$0BBFC: 10301000               move.b      (a0, d1.w), d0
$0BC00: e300                   asl.b       #$1, d0
$0BC02: e310                   roxl.b      #$1, d0
$0BC04: 41f80683               lea.l       $683.w, a0
$0BC08: 14380679               move.b      $679.w, d2
$0BC0C: 16302000               move.b      (a0, d2.w), d3
$0BC10: b700                   eor.b       d3, d0
$0BC12: 02000001               andi.b      #$1, d0
$0BC16: 1400                   move.b      d0, d2
$0BC18: 41f90000bc5e           lea.l       $bc5e.l, a0
$0BC1E: 11f0200008d8           move.b      (a0, d2.w), $8d8.w
$0BC24: 41f8070b               lea.l       $70b.w, a0
$0BC28: 11bc00131000           move.b      #$13, (a0, d1.w)
$0BC2E: 4eb90000bcdc           jsr         $bcdc.l
$0BC34: 4eb90000bc64           jsr         $bc64.l
$0BC3A: 533806a1               subq.b      #$1, $6a1.w
$0BC3E: 6a00fe7c               bpl.w       $babc
$0BC42: 103808de               move.b      $8de.w, d0
$0BC46: 67000014               beq.w       $bc5c
$0BC4A: 4eb90000c2c6           jsr         $c2c6.l
$0BC50: 4eb90000c164           jsr         $c164.l
$0BC56: 4eb90000bf3e           jsr         $bf3e.l
$0BC5C: 4e75                   rts         

; ---- SPRITE_PHASE_STEP ----
; Runtime: $0BC64-$0BCD4
$0BC64: 4241                   clr.w       d1  ; Advance ball animation, direction-dependent modulo 9
$0BC66: 4240                   clr.w       d0
$0BC68: 123806a1               move.b      $6a1.w, d1
$0BC6C: 41f806f7               lea.l       $6f7.w, a0
$0BC70: 4a301000               tst.b       (a0, d1.w)
$0BC74: 6a000016               bpl.w       $bc8c
$0BC78: 41f80733               lea.l       $733.w, a0
$0BC7C: 53301000               subq.b      #$1, (a0, d1.w)
$0BC80: 6a000020               bpl.w       $bca2
$0BC84: 11bc00081000           move.b      #$8, (a0, d1.w)
$0BC8A: 6016                   bra.b       $bca2
$0BC8C: 41f80733               lea.l       $733.w, a0
$0BC90: 52301000               addq.b      #$1, (a0, d1.w)
$0BC94: 0c3000091000           cmpi.b      #$9, (a0, d1.w)
$0BC9A: 6d000006               blt.w       $bca2
$0BC9E: 42301000               clr.b       (a0, d1.w)
$0BCA2: 41f8070b               lea.l       $70b.w, a0
$0BCA6: 10301000               move.b      (a0, d1.w), d0
$0BCAA: 02400020               andi.w      #$20, d0
$0BCAE: 67000022               beq.w       $bcd2
$0BCB2: 41f80729               lea.l       $729.w, a0  ; If special ball and tick mod 8 == 0, exchange sprite variants
$0BCB6: 10380608               move.b      $608.w, d0
$0BCBA: 02400007               andi.w      #$7, d0
$0BCBE: 66000012               bne.w       $bcd2
$0BCC2: 10301000               move.b      (a0, d1.w), d0
$0BCC6: 49f90000bcd4           lea.l       $bcd4.l, a4
$0BCCC: 11b400001000           move.b      (a4, d0.w), (a0, d1.w)
$0BCD2: 4e75                   rts         

; ---- SPRITE_FLASH_INDEX ----
; Runtime: $0BCD4-$0BCDC
flash_index_table: ; $BCD4; 0 and 1 are exchanged
    dc.b $01, $00, $02, $03, $04, $05, $06, $07

; ---- BALL_FIXED_POINT_MOVEMENT ----
; Runtime: $0BCDC-$0BEB2
$0BCDC: 4240                   clr.w       d0  ; Ball integrator: update vy, y, bounce, then x
$0BCDE: 4241                   clr.w       d1
$0BCE0: 4242                   clr.w       d2
$0BCE2: 4243                   clr.w       d3
$0BCE4: 123806a1               move.b      $6a1.w, d1
$0BCE8: 41f806cf               lea.l       $6cf.w, a0  ; Apply gravitational acceleration to 8.8 vy ($6D9:$6CF)
$0BCEC: 10301000               move.b      (a0, d1.w), d0
$0BCF0: 43f80715               lea.l       $715.w, a1
$0BCF4: d0311000               add.b       (a1, d1.w), d0
$0BCF8: 11801000               move.b      d0, (a0, d1.w)
$0BCFC: 45f806d9               lea.l       $6d9.w, a2
$0BD00: 10321000               move.b      (a2, d1.w), d0
$0BD04: 4243                   clr.w       d3
$0BD06: d103                   addx.b      d3, d0
$0BD08: 15801000               move.b      d0, (a2, d1.w)
$0BD0C: 10301000               move.b      (a0, d1.w), d0  ; Add 8.8 vy to y position ($6C5:$6BB)
$0BD10: 47f806bb               lea.l       $6bb.w, a3
$0BD14: d0331000               add.b       (a3, d1.w), d0
$0BD18: 17801000               move.b      d0, (a3, d1.w)
$0BD1C: 10321000               move.b      (a2, d1.w), d0
$0BD20: 49f806c5               lea.l       $6c5.w, a4
$0BD24: 16341000               move.b      (a4, d1.w), d3
$0BD28: d103                   addx.b      d3, d0
$0BD2A: 19801000               move.b      d0, (a4, d1.w)
$0BD2E: 41f8071f               lea.l       $71f.w, a0
$0BD32: 4243                   clr.w       d3
$0BD34: 16301000               move.b      (a0, d1.w), d3
$0BD38: b043                   cmp.w       d3, d0
$0BD3A: 6d000120               blt.w       $be5c
$0BD3E: 41f8071f               lea.l       $71f.w, a0  ; Reflect coarse y at floor $71F (usually 85)
$0BD42: 10301000               move.b      (a0, d1.w), d0
$0BD46: e300                   asl.b       #$1, d0
$0BD48: 41f806c5               lea.l       $6c5.w, a0
$0BD4C: 90301000               sub.b       (a0, d1.w), d0
$0BD50: 11801000               move.b      d0, (a0, d1.w)
$0BD54: 4eb90000beb2           jsr         $beb2.l  ; Negate signed vertical velocity
$0BD5A: 41f806d9               lea.l       $6d9.w, a0
$0BD5E: 10301000               move.b      (a0, d1.w), d0
$0BD62: 803010f6               or.b        -$a(a0, d1.w), d0
$0BD66: 67000028               beq.w       $bd90
$0BD6A: 41f8073d               lea.l       $73d.w, a0
$0BD6E: 52301000               addq.b      #$1, (a0, d1.w)
$0BD72: 4a3806a2               tst.b       $6a2.w
$0BD76: 66000018               bne.w       $bd90
$0BD7A: 4a3806a3               tst.b       $6a3.w
$0BD7E: 66000010               bne.w       $bd90
$0BD82: 11fc000a06a3           move.b      #$a, $6a3.w
$0BD88: 323c0003               move.w      #$3, d1
$0BD8C: 4eb8159a               jsr         $159a.w
$0BD90: 4241                   clr.w       d1
$0BD92: 123806a1               move.b      $6a1.w, d1
$0BD96: 41f8070b               lea.l       $70b.w, a0
$0BD9A: 10301000               move.b      (a0, d1.w), d0
$0BD9E: 02400008               andi.w      #$8, d0
$0BDA2: 67000008               beq.w       $bdac
$0BDA6: 4eb90000bf02           jsr         $bf02.l
$0BDAC: 4e71                   nop         
$0BDAE: 41f8070b               lea.l       $70b.w, a0
$0BDB2: 10301000               move.b      (a0, d1.w), d0
$0BDB6: 02400020               andi.w      #$20, d0
$0BDBA: 6700005e               beq.w       $be1a
$0BDBE: 10301000               move.b      (a0, d1.w), d0
$0BDC2: 02400010               andi.w      #$10, d0  ; Special-ball branch: alternate half/double vertical bounce
$0BDC6: 6700001e               beq.w       $bde6
$0BDCA: 4eb90000bf02           jsr         $bf02.l
$0BDD0: 41f8070b               lea.l       $70b.w, a0
$0BDD4: 10301000               move.b      (a0, d1.w), d0
$0BDD8: 020000ef               andi.b      #$ef, d0
$0BDDC: 11801000               move.b      d0, (a0, d1.w)
$0BDE0: 4ef90000be40           jmp         $be40.l
$0BDE6: 41f806cf               lea.l       $6cf.w, a0
$0BDEA: 10301000               move.b      (a0, d1.w), d0
$0BDEE: d0301000               add.b       (a0, d1.w), d0
$0BDF2: 11801000               move.b      d0, (a0, d1.w)
$0BDF6: 41f806d9               lea.l       $6d9.w, a0
$0BDFA: 10301000               move.b      (a0, d1.w), d0
$0BDFE: d100                   addx.b      d0, d0
$0BE00: 11801000               move.b      d0, (a0, d1.w)
$0BE04: 41f8070b               lea.l       $70b.w, a0
$0BE08: 10301000               move.b      (a0, d1.w), d0
$0BE0C: 00000030               ori.b       #$30, d0
$0BE10: 11801000               move.b      d0, (a0, d1.w)
$0BE14: 4ef90000be40           jmp         $be40.l
$0BE1A: 41f8070b               lea.l       $70b.w, a0
$0BE1E: 10301000               move.b      (a0, d1.w), d0
$0BE22: 02400010               andi.w      #$10, d0
$0BE26: 67000018               beq.w       $be40
$0BE2A: 4eb90000bf02           jsr         $bf02.l
$0BE30: 41f8070b               lea.l       $70b.w, a0
$0BE34: 10301000               move.b      (a0, d1.w), d0
$0BE38: 020000ef               andi.b      #$ef, d0
$0BE3C: 11801000               move.b      d0, (a0, d1.w)
$0BE40: 41f8070b               lea.l       $70b.w, a0
$0BE44: 10301000               move.b      (a0, d1.w), d0
$0BE48: 02400004               andi.w      #$4, d0
$0BE4C: 67000036               beq.w       $be84
$0BE50: 4eb90000bf20           jsr         $bf20.l
$0BE56: 4ef90000be84           jmp         $be84.l
$0BE5C: 41f806c5               lea.l       $6c5.w, a0
$0BE60: 4240                   clr.w       d0
$0BE62: 10301000               move.b      (a0, d1.w), d0
$0BE66: 0c400068               cmpi.w      #$68, d0
$0BE6A: 6d000018               blt.w       $be84
$0BE6E: 41f8070b               lea.l       $70b.w, a0
$0BE72: 42301000               clr.b       (a0, d1.w)
$0BE76: 423010e2               clr.b       -$1e(a0, d1.w)
$0BE7A: 4230103c               clr.b       $3c(a0, d1.w)
$0BE7E: 4ef90000beb0           jmp         $beb0.l
$0BE84: 41f806e3               lea.l       $6e3.w, a0  ; Add 8.8 vx to x position ($6ED:$6E3)
$0BE88: 10301000               move.b      (a0, d1.w), d0
$0BE8C: d030101e               add.b       $1e(a0, d1.w), d0
$0BE90: 11801000               move.b      d0, (a0, d1.w)
$0BE94: 4240                   clr.w       d0
$0BE96: 1030100a               move.b      $a(a0, d1.w), d0
$0BE9A: 16301014               move.b      $14(a0, d1.w), d3
$0BE9E: d103                   addx.b      d3, d0
$0BEA0: 1180100a               move.b      d0, $a(a0, d1.w)
$0BEA4: 0c4000b7               cmpi.w      #$b7, d0  ; Remove projectile upon reaching right or left world boundary
$0BEA8: 6cc4                   bge.b       $be6e
$0BEAA: 0c400003               cmpi.w      #$3, d0
$0BEAE: 6dbe                   blt.b       $be6e
$0BEB0: 4e75                   rts         

; ---- VELOCITY_HELPERS ----
; Runtime: $0BEB2-$0BF3E
$0BEB2: 41f806cf               lea.l       $6cf.w, a0  ; Negate 8.8 vertical velocity (two's complement)
$0BEB6: 10301000               move.b      (a0, d1.w), d0
$0BEBA: 0a0000ff               eori.b      #$ff, d0
$0BEBE: 5200                   addq.b      #$1, d0
$0BEC0: 11801000               move.b      d0, (a0, d1.w)
$0BEC4: 41f806d9               lea.l       $6d9.w, a0
$0BEC8: 10301000               move.b      (a0, d1.w), d0
$0BECC: 0a0000ff               eori.b      #$ff, d0
$0BED0: 4243                   clr.w       d3
$0BED2: d103                   addx.b      d3, d0
$0BED4: 11801000               move.b      d0, (a0, d1.w)
$0BED8: 4e75                   rts         
$0BEDA: 41f80701               lea.l       $701.w, a0  ; Negate 8.8 horizontal velocity (two's complement)
$0BEDE: 10301000               move.b      (a0, d1.w), d0
$0BEE2: 0a0000ff               eori.b      #$ff, d0
$0BEE6: 5200                   addq.b      #$1, d0
$0BEE8: 11801000               move.b      d0, (a0, d1.w)
$0BEEC: 41f806f7               lea.l       $6f7.w, a0
$0BEF0: 10301000               move.b      (a0, d1.w), d0
$0BEF4: 0a0000ff               eori.b      #$ff, d0
$0BEF8: 4243                   clr.w       d3
$0BEFA: d103                   addx.b      d3, d0
$0BEFC: 11801000               move.b      d0, (a0, d1.w)
$0BF00: 4e75                   rts         
$0BF02: 41f806d9               lea.l       $6d9.w, a0  ; Arithmetic divide-by-two for vertical velocity
$0BF06: 10301000               move.b      (a0, d1.w), d0
$0BF0A: e200                   asr.b       #$1, d0
$0BF0C: 11801000               move.b      d0, (a0, d1.w)
$0BF10: 41f806cf               lea.l       $6cf.w, a0
$0BF14: 10301000               move.b      (a0, d1.w), d0
$0BF18: e210                   roxr.b      #$1, d0
$0BF1A: 11801000               move.b      d0, (a0, d1.w)
$0BF1E: 4e75                   rts         
$0BF20: 41f806f7               lea.l       $6f7.w, a0  ; Arithmetic divide-by-two for horizontal velocity
$0BF24: 10301000               move.b      (a0, d1.w), d0
$0BF28: e200                   asr.b       #$1, d0
$0BF2A: 11801000               move.b      d0, (a0, d1.w)
$0BF2E: 41f80701               lea.l       $701.w, a0
$0BF32: 10301000               move.b      (a0, d1.w), d0
$0BF36: e210                   roxr.b      #$1, d0
$0BF38: 11801000               move.b      d0, (a0, d1.w)
$0BF3C: 4e75                   rts         

; ---- BALL_SPAWNER_AND_RAMPS ----
; Runtime: $0BF3E-$0C124
$0BF3E: 4240                   clr.w       d0  ; Spawn scheduler: accumulates distance until threshold 44
$0BF40: 4241                   clr.w       d1
$0BF42: 4242                   clr.w       d2
$0BF44: 103806a5               move.b      $6a5.w, d0
$0BF48: 660001d8               bne.w       $c122
$0BF4C: 103808d6               move.b      $8d6.w, d0
$0BF50: 0c40002c               cmpi.w      #$2c, d0
$0BF54: 6c000022               bge.w       $bf78
$0BF58: 103808d5               move.b      $8d5.w, d0
$0BF5C: d03808d3               add.b       $8d3.w, d0
$0BF60: 11c008d5               move.b      d0, $8d5.w
$0BF64: 103808d6               move.b      $8d6.w, d0
$0BF68: 163808d4               move.b      $8d4.w, d3
$0BF6C: d103                   addx.b      d3, d0
$0BF6E: 11c008d6               move.b      d0, $8d6.w
$0BF72: 4ef90000c122           jmp         $c122.l
$0BF78: 323c0003               move.w      #$3, d1  ; Choose a free projectile slot 3,2,1,0
$0BF7C: 41f8070b               lea.l       $70b.w, a0
$0BF80: 10301000               move.b      (a0, d1.w), d0
$0BF84: 6700000c               beq.w       $bf92
$0BF88: 5301                   subq.b      #$1, d1
$0BF8A: 6af0                   bpl.b       $bf7c
$0BF8C: 4ef90000c122           jmp         $c122.l
$0BF92: 11c106a1               move.b      d1, $6a1.w
$0BF96: 1038069c               move.b      $69c.w, d0
$0BF9A: 0c000040               cmpi.b      #$40, d0  ; Check 64-projectile total limit
$0BF9E: 6d00000e               blt.w       $bfae
$0BFA2: 11fc0001069d           move.b      #$1, $69d.w
$0BFA8: 4ef90000c122           jmp         $c122.l
$0BFAE: 5238069c               addq.b      #$1, $69c.w
$0BFB2: 4241                   clr.w       d1
$0BFB4: 123806a1               move.b      $6a1.w, d1
$0BFB8: 103808df               move.b      $8df.w, d0
$0BFBC: 41f80715               lea.l       $715.w, a0  ; Give spawned ball current gravity ($8DF)
$0BFC0: 11801000               move.b      d0, (a0, d1.w)
$0BFC4: 303c0055               move.w      #$55, d0  ; Ball floor=85
$0BFC8: 41f8071f               lea.l       $71f.w, a0
$0BFCC: 11801000               move.b      d0, (a0, d1.w)
$0BFD0: 10380608               move.b      $608.w, d0
$0BFD4: e818                   ror.b       #$4, d0
$0BFD6: 163900018869           move.b      $18869.l, d3
$0BFDC: b700                   eor.b       d3, d0
$0BFDE: d0390001886c           add.b       $1886c.l, d0
$0BFE4: 1800                   move.b      d0, d4
$0BFE6: 02400007               andi.w      #$7, d0
$0BFEA: 3400                   move.w      d0, d2
$0BFEC: 41f90000c124           lea.l       $c124.l, a0  ; Select initial Y from $C124 table
$0BFF2: 43f806c5               lea.l       $6c5.w, a1
$0BFF6: 13b020001000           move.b      (a0, d2.w), (a1, d1.w)
$0BFFC: 41f806bb               lea.l       $6bb.w, a0
$0C000: 42301000               clr.b       (a0, d1.w)
$0C004: 41f806cf               lea.l       $6cf.w, a0
$0C008: 42301000               clr.b       (a0, d1.w)
$0C00C: 41f806d9               lea.l       $6d9.w, a0
$0C010: 42301000               clr.b       (a0, d1.w)
$0C014: 41f8070b               lea.l       $70b.w, a0  ; Set initial projectile state ($01)
$0C018: 11bc00011000           move.b      #$1, (a0, d1.w)
$0C01E: 41f80701               lea.l       $701.w, a0  ; Set initial vx from global 8.8 value ($8D4:$8D3)
$0C022: 11b808d31000           move.b      $8d3.w, (a0, d1.w)
$0C028: 41f806f7               lea.l       $6f7.w, a0
$0C02C: 11b808d41000           move.b      $8d4.w, (a0, d1.w)
$0C032: 1004                   move.b      d4, d0
$0C034: 6a000018               bpl.w       $c04e
$0C038: 41f806ed               lea.l       $6ed.w, a0
$0C03C: 11bc00b61000           move.b      #$b6, (a0, d1.w)
$0C042: 4eb90000beda           jsr         $beda.l
$0C048: 4ef90000c058           jmp         $c058.l
$0C04E: 41f806ed               lea.l       $6ed.w, a0
$0C052: 11bc00041000           move.b      #$4, (a0, d1.w)
$0C058: 423808d5               clr.b       $8d5.w
$0C05C: 423808d6               clr.b       $8d6.w
$0C060: 103808e8               move.b      $8e8.w, d0  ; Select random speed-gate / special-ball table entry
$0C064: 02400007               andi.w      #$7, d0
$0C068: 3400                   move.w      d0, d2
$0C06A: 103808d4               move.b      $8d4.w, d0
$0C06E: 0c000001               cmpi.b      #$1, d0
$0C072: 6d000018               blt.w       $c08c
$0C076: 103808d3               move.b      $8d3.w, d0
$0C07A: 41f90000c134           lea.l       $c134.l, a0
$0C080: 4243                   clr.w       d3
$0C082: 16302000               move.b      (a0, d2.w), d3
$0C086: b043                   cmp.w       d3, d0
$0C088: 6c000018               bge.w       $c0a2
$0C08C: 103808d3               move.b      $8d3.w, d0  ; Increase fractional horizontal speed by 8/256 internal units
$0C090: 5000                   addq.b      #$8, d0
$0C092: 11c008d3               move.b      d0, $8d3.w
$0C096: 4243                   clr.w       d3
$0C098: 103808d4               move.b      $8d4.w, d0
$0C09C: d103                   addx.b      d3, d0
$0C09E: 11c008d4               move.b      d0, $8d4.w
$0C0A2: 103808df               move.b      $8df.w, d0  ; Increase gravity by 1/256, up to 56/256
$0C0A6: 0c000038               cmpi.b      #$38, d0
$0C0AA: 6c000006               bge.w       $c0b2
$0C0AE: 523808df               addq.b      #$1, $8df.w
$0C0B2: 4241                   clr.w       d1
$0C0B4: 123806a1               move.b      $6a1.w, d1
$0C0B8: 4eb8785c               jsr         $785c.w
$0C0BC: 02400007               andi.w      #$7, d0
$0C0C0: 41f80733               lea.l       $733.w, a0
$0C0C4: 11801000               move.b      d0, (a0, d1.w)
$0C0C8: 41f80729               lea.l       $729.w, a0
$0C0CC: 11801000               move.b      d0, (a0, d1.w)
$0C0D0: 3001                   move.w      d1, d0
$0C0D2: 4243                   clr.w       d3
$0C0D4: 41f90000c12c           lea.l       $c12c.l, a0
$0C0DA: 16302000               move.b      (a0, d2.w), d3
$0C0DE: b043                   cmp.w       d3, d0
$0C0E0: 6d000040               blt.w       $c122
$0C0E4: 41f8070b               lea.l       $70b.w, a0  ; Convert projectile into special ($31) variant
$0C0E8: 11bc00311000           move.b      #$31, (a0, d1.w)
$0C0EE: 10380608               move.b      $608.w, d0
$0C0F2: d0390001886f           add.b       $1886f.l, d0
$0C0F8: 02400001               andi.w      #$1, d0
$0C0FC: 3400                   move.w      d0, d2
$0C0FE: 41f80729               lea.l       $729.w, a0
$0C102: 11bc00011000           move.b      #$1, (a0, d1.w)
$0C108: 41f80733               lea.l       $733.w, a0
$0C10C: 11bc00001000           move.b      #$0, (a0, d1.w)
$0C112: 41f90000c124           lea.l       $c124.l, a0
$0C118: 43f806c5               lea.l       $6c5.w, a1
$0C11C: 13b020001000           move.b      (a0, d2.w), (a1, d1.w)
$0C122: 4e75                   rts         

; ---- TABLES ----
; Runtime: $0C124-$0C164
initial_spawn_y:  ; $0C124
    dc.b $20, $30, $40, $20, $30, $40, $20, $20
special_slot_threshold:  ; $0C12C
    dc.b $04, $03, $03, $04, $02, $01, $00, $01
speed_gate_threshold:  ; $0C134
    dc.b $40, $60, $80, $A0, $C0, $E0, $E0, $00
other_bitmap_lookup_data:  ; $0C13C
    dc.b $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $0F, $C0, $3F, $F0, $7F, $F8, $FF, $FC, $FF, $FC, $FF, $FC, $FF, $FC, $7F, $F8, $3F, $F0, $0F, $C0, $00, $00, $00, $00

; ---- SPRITE_AND_COLLISION_SERVICE ----
; Runtime: $0C164-$0C3EC
$0C164: 4240                   clr.w       d0  ; Erase previous projectile sprite positions
$0C166: 11fc000306a1           move.b      #$3, $6a1.w
$0C16C: 2e380644               move.l      $644.w, d7
$0C170: 068700007800           addi.l      #$7800, d7
$0C176: 5987                   subq.l      #$4, d7
$0C178: 2c47                   movea.l     d7, a6
$0C17A: 4eb90000c1e4           jsr         $c1e4.l
$0C180: 533806a1               subq.b      #$1, $6a1.w
$0C184: 6af4                   bpl.b       $c17a
$0C186: 4e75                   rts         
$0C188: 4247                   clr.w       d7
$0C18A: 1e3806a1               move.b      $6a1.w, d7
$0C18E: 3a07                   move.w      d7, d5
$0C190: e545                   asl.w       #$2, d5
$0C192: 47f807a2               lea.l       $7a2.w, a3
$0C196: 2a335000               move.l      (a3, d5.w), d5
$0C19A: 6700003e               beq.w       $c1da
$0C19E: 2645                   movea.l     d5, a3
$0C1A0: 028500007ffe           andi.l      #$7ffe, d5
$0C1A6: 06850002c5ca           addi.l      #$2c5ca, d5
$0C1AC: 2845                   movea.l     d5, a4
$0C1AE: 2694                   move.l      (a4), (a3)
$0C1B0: 276c00a000a0           move.l      $a0(a4), $a0(a3)
$0C1B6: 276c01400140           move.l      $140(a4), $140(a3)
$0C1BC: 276c01e001e0           move.l      $1e0(a4), $1e0(a3)
$0C1C2: 276c02800280           move.l      $280(a4), $280(a3)
$0C1C8: 276c03200320           move.l      $320(a4), $320(a3)
$0C1CE: 276c03c003c0           move.l      $3c0(a4), $3c0(a3)
$0C1D4: 276c04600460           move.l      $460(a4), $460(a3)
$0C1DA: 47f806c5               lea.l       $6c5.w, a3
$0C1DE: 303c00b6               move.w      #$b6, d0
$0C1E2: 600e                   bra.b       $c1f2
$0C1E4: 4247                   clr.w       d7
$0C1E6: 1e3806a1               move.b      $6a1.w, d7
$0C1EA: 47f806c5               lea.l       $6c5.w, a3
$0C1EE: 303c00b5               move.w      #$b5, d0
$0C1F2: 90337000               sub.b       (a3, d7.w), d0
$0C1F6: 04000060               subi.b      #$60, d0
$0C1FA: 3a07                   move.w      d7, d5
$0C1FC: e545                   asl.w       #$2, d5
$0C1FE: 47f807a2               lea.l       $7a2.w, a3
$0C202: 42b35000               clr.l       (a3, d5.w)
$0C206: 0c400008               cmpi.w      #$8, d0
$0C20A: 6c0000b8               bge.w       $c2c4
$0C20E: d040                   add.w       d0, d0
$0C210: 41f90000c14c           lea.l       $c14c.l, a0
$0C216: 90c0                   suba.w      d0, a0
$0C218: 47f806ed               lea.l       $6ed.w, a3
$0C21C: 4241                   clr.w       d1
$0C21E: 12337000               move.b      (a3, d7.w), d1
$0C222: 49f900019696           lea.l       $19696.l, a4
$0C228: 0c410010               cmpi.w      #$10, d1
$0C22C: 6c000012               bge.w       $c240
$0C230: 49f90001969a           lea.l       $1969a.l, a4
$0C236: 0c410008               cmpi.w      #$8, d1
$0C23A: 6d000088               blt.w       $c2c4
$0C23E: 6016                   bra.b       $c256
$0C240: 0c4100a8               cmpi.w      #$a8, d1
$0C244: 6d000010               blt.w       $c256
$0C248: 49f90001969e           lea.l       $1969e.l, a4
$0C24E: 0c4100b0               cmpi.w      #$b0, d1
$0C252: 6c000070               bge.w       $c2c4
$0C256: 1e01                   move.b      d1, d7
$0C258: 02470007               andi.w      #$7, d7
$0C25C: de47                   add.w       d7, d7
$0C25E: 024100f8               andi.w      #$f8, d1
$0C262: e449                   lsr.w       #$2, d1
$0C264: 224e                   movea.l     a6, a1
$0C266: d2c1                   adda.w      d1, a1
$0C268: 3c3c0007               move.w      #$7, d6
$0C26C: 0c3800070678           cmpi.b      #$7, $678.w
$0C272: 66000020               bne.w       $c294
$0C276: 123806a1               move.b      $6a1.w, d1
$0C27A: 4bf806f7               lea.l       $6f7.w, a5
$0C27E: 10351000               move.b      (a5, d1.w), d0
$0C282: 8035100a               or.b        $a(a5, d1.w), d0
$0C286: 6700000c               beq.w       $c294
$0C28A: e541                   asl.w       #$2, d1
$0C28C: 4bf807a2               lea.l       $7a2.w, a5
$0C290: 2b891000               move.l      a1, (a5, d1.w)
$0C294: 7000                   moveq       #$0, d0
$0C296: 3018                   move.w      (a0)+, d0
$0C298: 2814                   move.l      (a4), d4
$0C29A: 4844                   swap        d4
$0C29C: eeb8                   ror.l       d7, d0
$0C29E: c084                   and.l       d4, d0
$0C2A0: 2800                   move.l      d0, d4
$0C2A2: 4684                   not.l       d4
$0C2A4: 3a04                   move.w      d4, d5
$0C2A6: ca51                   and.w       (a1), d5
$0C2A8: 8a40                   or.w        d0, d5
$0C2AA: 3285                   move.w      d5, (a1)
$0C2AC: 4840                   swap        d0
$0C2AE: 4844                   swap        d4
$0C2B0: 3a04                   move.w      d4, d5
$0C2B2: ca690002               and.w       $2(a1), d5
$0C2B6: 8a40                   or.w        d0, d5
$0C2B8: 33450002               move.w      d5, $2(a1)
$0C2BC: 43e900a0               lea.l       $a0(a1), a1
$0C2C0: 51ceffd2               dbra        d6, $c294
$0C2C4: 4e75                   rts         
$0C2C6: 4241                   clr.w       d1  ; Draw projectile bitmap: animation variant and phase
$0C2C8: 4242                   clr.w       d2
$0C2CA: 22780644               movea.l     $644.w, a1
$0C2CE: 303c0000               move.w      #$0, d0
$0C2D2: 3c3c000b               move.w      #$b, d6
$0C2D6: 9bcd                   suba.l      a5, a5
$0C2D8: 45f806ed               lea.l       $6ed.w, a2
$0C2DC: 47f806c5               lea.l       $6c5.w, a3
$0C2E0: 4df8077a               lea.l       $77a.w, a6
$0C2E4: 363c0003               move.w      #$3, d3
$0C2E8: 207c0001e2bc           movea.l     #$1e2bc, a0
$0C2EE: 12323000               move.b      (a2, d3.w), d1
$0C2F2: 183230f6               move.b      -$a(a2, d3.w), d4
$0C2F6: e314                   roxl.b      #$1, d4
$0C2F8: e351                   roxl.w      #$1, d1
$0C2FA: 14333000               move.b      (a3, d3.w), d2
$0C2FE: 06420060               addi.w      #$60, d2
$0C302: 4284                   clr.l       d4
$0C304: 1832303c               move.b      $3c(a2, d3.w), d4
$0C308: c8fc06e0               mulu.w      #$6e0, d4
$0C30C: d1c4                   adda.l      d4, a0
$0C30E: 4284                   clr.l       d4
$0C310: 18323046               move.b      $46(a2, d3.w), d4
$0C314: d844                   add.w       d4, d4
$0C316: d1c4                   adda.l      d4, a0
$0C318: 4eb90001bafe           jsr         $1bafe.l
$0C31E: 3803                   move.w      d3, d4
$0C320: e544                   asl.w       #$2, d4
$0C322: 2d894000               move.l      a1, (a6, d4.w)
$0C326: 51cbffc0               dbra        d3, $c2e8
$0C32A: 4e75                   rts         
$0C32C: 41f806a7               lea.l       $6a7.w, a0  ; Test original bitmap/mask collisions
$0C330: 43f806b1               lea.l       $6b1.w, a1
$0C334: 4240                   clr.w       d0
$0C336: 103c0003               move.b      #$3, d0
$0C33A: 42300000               clr.b       (a0, d0.w)
$0C33E: 42310000               clr.b       (a1, d0.w)
$0C342: 51c8fff6               dbra        d0, $c33a
$0C346: 4241                   clr.w       d1
$0C348: 4242                   clr.w       d2
$0C34A: 3c3c000b               move.w      #$b, d6
$0C34E: 9bcd                   suba.l      a5, a5
$0C350: 45f806ed               lea.l       $6ed.w, a2
$0C354: 47f806c5               lea.l       $6c5.w, a3
$0C358: 49f8077a               lea.l       $77a.w, a4
$0C35C: 363c0003               move.w      #$3, d3
$0C360: 3803                   move.w      d3, d4
$0C362: e544                   asl.w       #$2, d4
$0C364: 28344000               move.l      (a4, d4.w), d4
$0C368: 6700007c               beq.w       $c3e6
$0C36C: 2244                   movea.l     d4, a1
$0C36E: 4281                   clr.l       d1
$0C370: 12323000               move.b      (a2, d3.w), d1
$0C374: 183230f6               move.b      -$a(a2, d3.w), d4
$0C378: e314                   roxl.b      #$1, d4
$0C37A: e351                   roxl.w      #$1, d1
$0C37C: 14333000               move.b      (a3, d3.w), d2
$0C380: 06420060               addi.w      #$60, d2
$0C384: 207c0001e2bc           movea.l     #$1e2bc, a0
$0C38A: 4284                   clr.l       d4
$0C38C: 1832303c               move.b      $3c(a2, d3.w), d4
$0C390: c8fc06e0               mulu.w      #$6e0, d4
$0C394: d1c4                   adda.l      d4, a0
$0C396: 4284                   clr.l       d4
$0C398: 18323046               move.b      $46(a2, d3.w), d4
$0C39C: d844                   add.w       d4, d4
$0C39E: d1c4                   adda.l      d4, a0
$0C3A0: 4280                   clr.l       d0
$0C3A2: 4eb90001bca8           jsr         $1bca8.l
$0C3A8: 4a3806a5               tst.b       $6a5.w
$0C3AC: 66000012               bne.w       $c3c0
$0C3B0: 0c410077               cmpi.w      #$77, d1
$0C3B4: 6d000030               blt.w       $c3e6
$0C3B8: 0c41010e               cmpi.w      #$10e, d1
$0C3BC: 6c000028               bge.w       $c3e6
$0C3C0: 4eb90001bdba           jsr         $1bdba.l
$0C3C6: 4a80                   tst.l       d0
$0C3C8: 6700000c               beq.w       $c3d6
$0C3CC: 43f806a7               lea.l       $6a7.w, a1
$0C3D0: 13bc00013000           move.b      #$1, (a1, d3.w)
$0C3D6: 4a81                   tst.l       d1
$0C3D8: 6700000c               beq.w       $c3e6
$0C3DC: 43f806b1               lea.l       $6b1.w, a1
$0C3E0: 13bc00013000           move.b      #$1, (a1, d3.w)
$0C3E6: 51cbff78               dbra        d3, $c360
$0C3EA: 4e75                   rts         

; ---- SHIELD_ORIENTATION_TABLE_DISPATCH ----
; Runtime: $0C3EC-$0C4BE
$0C3EC: 4240                   clr.w       d0  ; Determine shield animation, side, and height from lookup tables
$0C3EE: 4241                   clr.w       d1
$0C3F0: 4242                   clr.w       d2
$0C3F2: 4a3806a5               tst.b       $6a5.w
$0C3F6: 660000c4               bne.w       $c4bc
$0C3FA: 14380679               move.b      $679.w, d2
$0C3FE: 41f80850               lea.l       $850.w, a0
$0C402: 10302000               move.b      (a0, d2.w), d0
$0C406: 0240000f               andi.w      #$f, d0
$0C40A: 1200                   move.b      d0, d1
$0C40C: 41f90000c4be           lea.l       $c4be.l, a0
$0C412: 11f01000084a           move.b      (a0, d1.w), $84a.w
$0C418: 41f807f3               lea.l       $7f3.w, a0
$0C41C: 10302000               move.b      (a0, d2.w), d0
$0C420: c0fc0009               mulu.w      #$9, d0
$0C424: d038084a               add.b       $84a.w, d0
$0C428: 1200                   move.b      d0, d1
$0C42A: 41f90000c4ce           lea.l       $c4ce.l, a0
$0C430: 10301000               move.b      (a0, d1.w), d0
$0C434: 6a00001c               bpl.w       $c452
$0C438: 02400003               andi.w      #$3, d0
$0C43C: 11c0084a               move.b      d0, $84a.w
$0C440: 41f80683               lea.l       $683.w, a0
$0C444: 10302000               move.b      (a0, d2.w), d0
$0C448: 0a000001               eori.b      #$1, d0
$0C44C: e500                   asl.b       #$2, d0
$0C44E: d038084a               add.b       $84a.w, d0
$0C452: 41f807f3               lea.l       $7f3.w, a0
$0C456: 11802000               move.b      d0, (a0, d2.w)
$0C45A: 1200                   move.b      d0, d1
$0C45C: 41f90000c514           lea.l       $c514.l, a0
$0C462: 11f0100006f1           move.b      (a0, d1.w), $6f1.w
$0C468: 023800f806f1           andi.b      #$f8, $6f1.w
$0C46E: 41f90000c522           lea.l       $c522.l, a0
$0C474: 11f0100006c9           move.b      (a0, d1.w), $6c9.w
$0C47A: 41f90000c50d           lea.l       $c50d.l, a0
$0C480: 11f0100008dd           move.b      (a0, d1.w), $8dd.w
$0C486: 41f90000c529           lea.l       $c529.l, a0
$0C48C: 43f80683               lea.l       $683.w, a1
$0C490: 13b010002000           move.b      (a0, d1.w), (a1, d2.w)
$0C496: 41f90000c530           lea.l       $c530.l, a0
$0C49C: 43f8067d               lea.l       $67d.w, a1
$0C4A0: 13b010002000           move.b      (a0, d1.w), (a1, d2.w)
$0C4A6: 41f90000c51b           lea.l       $c51b.l, a0
$0C4AC: 43f80680               lea.l       $680.w, a1
$0C4B0: 13b010002000           move.b      (a0, d1.w), (a1, d2.w)
$0C4B6: 023100f82000           andi.b      #$f8, (a1, d2.w)
$0C4BC: 4e75                   rts         

; ---- BITMAP_DRAW_AND_MASK_COLLISION_HELPERS ----
; Runtime: $1BAFE-$1BEF0
$1BAFE: 48e7fffe               movem.l     d0-d7/a0-a6, -(a7)  ; Generic sprite painter called by the bonus renderer
$1BB02: 0281000001ff           andi.l      #$1ff, d1
$1BB08: 3e01                   move.w      d1, d7
$1BB0A: 0247000f               andi.w      #$f, d7
$1BB0E: e249                   lsr.w       #$1, d1
$1BB10: 6012                   bra.b       $1bb24
$1BB12: 48e7fffe               movem.l     d0-d7/a0-a6, -(a7)
$1BB16: 0281000000ff           andi.l      #$ff, d1
$1BB1C: 3e01                   move.w      d1, d7
$1BB1E: 02470007               andi.w      #$7, d7
$1BB22: de47                   add.w       d7, d7
$1BB24: 028200000fff           andi.l      #$fff, d2
$1BB2A: 0c4200c8               cmpi.w      #$c8, d2
$1BB2E: 6c0000da               bge.w       $1bc0a
$1BB32: 3602                   move.w      d2, d3
$1BB34: d646                   add.w       d6, d3
$1BB36: 0c4300c9               cmpi.w      #$c9, d3
$1BB3A: 6d000008               blt.w       $1bb44
$1BB3E: 3c3c00c8               move.w      #$c8, d6
$1BB42: 9c42                   sub.w       d2, d6
$1BB44: 5346                   subq.w      #$1, d6
$1BB46: 3602                   move.w      d2, d3
$1BB48: c4fc00a0               mulu.w      #$a0, d2
$1BB4C: 024100f8               andi.w      #$f8, d1
$1BB50: 3a01                   move.w      d1, d5
$1BB52: e44d                   lsr.w       #$2, d5
$1BB54: d445                   add.w       d5, d2
$1BB56: 02427ffe               andi.w      #$7ffe, d2
$1BB5A: d3c2                   adda.l      d2, a1
$1BB5C: 93fc00000004           suba.l      #$4, a1
$1BB62: bafc0000               cmpa.w      #$0, a5
$1BB66: 66000038               bne.w       $1bba0
$1BB6A: 49f900019696           lea.l       $19696.l, a4
$1BB70: 0c410010               cmpi.w      #$10, d1
$1BB74: 6c000012               bge.w       $1bb88
$1BB78: 49f90001969a           lea.l       $1969a.l, a4
$1BB7E: 0c410008               cmpi.w      #$8, d1
$1BB82: 6d000086               blt.w       $1bc0a
$1BB86: 602c                   bra.b       $1bbb4
$1BB88: 0c4100a8               cmpi.w      #$a8, d1
$1BB8C: 6d000026               blt.w       $1bbb4
$1BB90: 49f90001969e           lea.l       $1969e.l, a4
$1BB96: 0c4100b0               cmpi.w      #$b0, d1
$1BB9A: 6c00006e               bge.w       $1bc0a
$1BB9E: 6014                   bra.b       $1bbb4
$1BBA0: 04430010               subi.w      #$10, d3
$1BBA4: c6fc0028               mulu.w      #$28, d3
$1BBA8: e449                   lsr.w       #$2, d1
$1BBAA: d243                   add.w       d3, d1
$1BBAC: 49f90001a324           lea.l       $1a324.l, a4
$1BBB2: d8c1                   adda.w      d1, a4
$1BBB4: 23c900018934           move.l      a1, $18934.l
$1BBBA: 2c7c00000000           movea.l     #$0, a6
$1BBC0: 4a380616               tst.b       $616.w
$1BBC4: 67000006               beq.w       $1bbcc
$1BBC8: 4240                   clr.w       d0
$1BBCA: 6028                   bra.b       $1bbf4
$1BBCC: 4a79000096de           tst.w       $96de.l
$1BBD2: 67000020               beq.w       $1bbf4
$1BBD6: 2a09                   move.l      a1, d5
$1BBD8: 028500007ffe           andi.l      #$7ffe, d5
$1BBDE: 8afc00a0               divu.w      #$a0, d5
$1BBE2: 2205                   move.l      d5, d1
$1BBE4: cafc0028               mulu.w      #$28, d5
$1BBE8: 4841                   swap        d1
$1BBEA: da41                   add.w       d1, d5
$1BBEC: dab9000096d8           add.l       $96d8.l, d5
$1BBF2: 2c45                   movea.l     d5, a6
$1BBF4: 4a40                   tst.w       d0
$1BBF6: 6700000a               beq.w       $1bc02
$1BBFA: 4eb90001bc16           jsr         $1bc16.l
$1BC00: 600e                   bra.b       $1bc10
$1BC02: 4eb90001bc26           jsr         $1bc26.l
$1BC08: 6006                   bra.b       $1bc10
$1BC0A: 42b900018934           clr.l       $18934.l
$1BC10: 4cdf7fff               movem.l     (a7)+, d0-d7/a0-a6
$1BC14: 4e75                   rts         
$1BC16: 26780640               movea.l     $640.w, a3
$1BC1A: 26c9                   move.l      a1, (a3)+
$1BC1C: 36c6                   move.w      d6, (a3)+
$1BC1E: 526bfffe               addq.w      #$1, -$2(a3)
$1BC22: 21cb0640               move.l      a3, $640.w
$1BC26: 7000                   moveq       #$0, d0
$1BC28: 7200                   moveq       #$0, d1
$1BC2A: 7400                   moveq       #$0, d2
$1BC2C: 7600                   moveq       #$0, d3
$1BC2E: 3010                   move.w      (a0), d0
$1BC30: 32280028               move.w      $28(a0), d1
$1BC34: 34280050               move.w      $50(a0), d2
$1BC38: 36280078               move.w      $78(a0), d3
$1BC3C: 4840                   swap        d0
$1BC3E: 4841                   swap        d1
$1BC40: 4842                   swap        d2
$1BC42: 4843                   swap        d3
$1BC44: 2814                   move.l      (a4), d4
$1BC46: d9cd                   adda.l      a5, a4
$1BC48: eeb8                   ror.l       d7, d0
$1BC4A: eeb9                   ror.l       d7, d1
$1BC4C: eeba                   ror.l       d7, d2
$1BC4E: eebb                   ror.l       d7, d3
$1BC50: c084                   and.l       d4, d0
$1BC52: c284                   and.l       d4, d1
$1BC54: c484                   and.l       d4, d2
$1BC56: c684                   and.l       d4, d3
$1BC58: 2800                   move.l      d0, d4
$1BC5A: 8881                   or.l        d1, d4
$1BC5C: 8882                   or.l        d2, d4
$1BC5E: 8883                   or.l        d3, d4
$1BC60: bdfc00000000           cmpa.l      #$0, a6
$1BC66: 6706                   beq.b       $1bc6e
$1BC68: 8996                   or.l        d4, (a6)
$1BC6A: 4dee0028               lea.l       $28(a6), a6
$1BC6E: 4684                   not.l       d4
$1BC70: 2a04                   move.l      d4, d5
$1BC72: ca91                   and.l       (a1), d5
$1BC74: 8a80                   or.l        d0, d5
$1BC76: 2285                   move.l      d5, (a1)
$1BC78: 2a04                   move.l      d4, d5
$1BC7A: caa90028               and.l       $28(a1), d5
$1BC7E: 8a81                   or.l        d1, d5
$1BC80: 23450028               move.l      d5, $28(a1)
$1BC84: 2a04                   move.l      d4, d5
$1BC86: caa90050               and.l       $50(a1), d5
$1BC8A: 8a82                   or.l        d2, d5
$1BC8C: 23450050               move.l      d5, $50(a1)
$1BC90: c8a90078               and.l       $78(a1), d4
$1BC94: 8883                   or.l        d3, d4
$1BC96: 23440078               move.l      d4, $78(a1)
$1BC9A: 43e900a0               lea.l       $a0(a1), a1
$1BC9E: 41e800a0               lea.l       $a0(a0), a0
$1BCA2: 51ceff82               dbra        d6, $1bc26
$1BCA6: 4e75                   rts         
$1BCA8: 48e7fffe               movem.l     d0-d7/a0-a6, -(a7)  ; Masked sprite compositor using image/coverage buffer
$1BCAC: 0281000001ff           andi.l      #$1ff, d1
$1BCB2: 3e01                   move.w      d1, d7
$1BCB4: 0247000f               andi.w      #$f, d7
$1BCB8: e249                   lsr.w       #$1, d1
$1BCBA: 6012                   bra.b       $1bcce
$1BCBC: 48e7fffe               movem.l     d0-d7/a0-a6, -(a7)
$1BCC0: 0281000000ff           andi.l      #$ff, d1
$1BCC6: 3e01                   move.w      d1, d7
$1BCC8: 02470007               andi.w      #$7, d7
$1BCCC: de47                   add.w       d7, d7
$1BCCE: 028200000fff           andi.l      #$fff, d2
$1BCD4: 0c4200c8               cmpi.w      #$c8, d2
$1BCD8: 6c00007c               bge.w       $1bd56
$1BCDC: 3602                   move.w      d2, d3
$1BCDE: d646                   add.w       d6, d3
$1BCE0: 0c4300c9               cmpi.w      #$c9, d3
$1BCE4: 6d000008               blt.w       $1bcee
$1BCE8: 3c3c00c8               move.w      #$c8, d6
$1BCEC: 9c42                   sub.w       d2, d6
$1BCEE: 5346                   subq.w      #$1, d6
$1BCF0: c4fc00a0               mulu.w      #$a0, d2
$1BCF4: 024100f8               andi.w      #$f8, d1
$1BCF8: 3a01                   move.w      d1, d5
$1BCFA: e44d                   lsr.w       #$2, d5
$1BCFC: d445                   add.w       d5, d2
$1BCFE: 02427ffe               andi.w      #$7ffe, d2
$1BD02: d3c2                   adda.l      d2, a1
$1BD04: 93fc00000004           suba.l      #$4, a1
$1BD0A: 2809                   move.l      a1, d4
$1BD0C: 028400007ffe           andi.l      #$7ffe, d4
$1BD12: 06840002c5ca           addi.l      #$2c5ca, d4
$1BD18: 2444                   movea.l     d4, a2
$1BD1A: 2a3900019696           move.l      $19696.l, d5
$1BD20: 0c410010               cmpi.w      #$10, d1
$1BD24: 6c000012               bge.w       $1bd38
$1BD28: 2a390001969a           move.l      $1969a.l, d5
$1BD2E: 0c410008               cmpi.w      #$8, d1
$1BD32: 6d000022               blt.w       $1bd56
$1BD36: 6016                   bra.b       $1bd4e
$1BD38: 0c4100a8               cmpi.w      #$a8, d1
$1BD3C: 6d000010               blt.w       $1bd4e
$1BD40: 2a390001969e           move.l      $1969e.l, d5
$1BD46: 0c4100b0               cmpi.w      #$b0, d1
$1BD4A: 6c00000a               bge.w       $1bd56
$1BD4E: 4845                   swap        d5
$1BD50: 4eb90001bd5c           jsr         $1bd5c.l
$1BD56: 4cdf7fff               movem.l     (a7)+, d0-d7/a0-a6
$1BD5A: 4e75                   rts         
$1BD5C: 7000                   moveq       #$0, d0
$1BD5E: 3010                   move.w      (a0), d0
$1BD60: 80680028               or.w        $28(a0), d0
$1BD64: 80680050               or.w        $50(a0), d0
$1BD68: 80680078               or.w        $78(a0), d0
$1BD6C: eeb8                   ror.l       d7, d0
$1BD6E: c085                   and.l       d5, d0
$1BD70: 4840                   swap        d0
$1BD72: 2200                   move.l      d0, d1
$1BD74: 4681                   not.l       d1
$1BD76: 2800                   move.l      d0, d4
$1BD78: c892                   and.l       (a2), d4
$1BD7A: c391                   and.l       d1, (a1)
$1BD7C: 8991                   or.l        d4, (a1)
$1BD7E: 2800                   move.l      d0, d4
$1BD80: c8aa0028               and.l       $28(a2), d4
$1BD84: c3a90028               and.l       d1, $28(a1)
$1BD88: 89a90028               or.l        d4, $28(a1)
$1BD8C: 2800                   move.l      d0, d4
$1BD8E: c8aa0050               and.l       $50(a2), d4
$1BD92: c3a90050               and.l       d1, $50(a1)
$1BD96: 89a90050               or.l        d4, $50(a1)
$1BD9A: 2800                   move.l      d0, d4
$1BD9C: c8aa0078               and.l       $78(a2), d4
$1BDA0: c3a90078               and.l       d1, $78(a1)
$1BDA4: 89a90078               or.l        d4, $78(a1)
$1BDA8: 45ea00a0               lea.l       $a0(a2), a2
$1BDAC: 43e900a0               lea.l       $a0(a1), a1
$1BDB0: 41e800a0               lea.l       $a0(a0), a0
$1BDB4: 51ceffa6               dbra        d6, $1bd5c
$1BDB8: 4e75                   rts         
$1BDBA: 48e7fffe               movem.l     d0-d7/a0-a6, -(a7)  ; Pixel-mask collision: returns independent contact bit masks in D0/D1
$1BDBE: 0281000001ff           andi.l      #$1ff, d1
$1BDC4: 3e01                   move.w      d1, d7
$1BDC6: 0247000f               andi.w      #$f, d7
$1BDCA: e249                   lsr.w       #$1, d1
$1BDCC: 6012                   bra.b       $1bde0
$1BDCE: 48e7fffe               movem.l     d0-d7/a0-a6, -(a7)
$1BDD2: 0281000000ff           andi.l      #$ff, d1
$1BDD8: 3e01                   move.w      d1, d7
$1BDDA: 02470007               andi.w      #$7, d7
$1BDDE: de47                   add.w       d7, d7
$1BDE0: 0282000000ff           andi.l      #$ff, d2
$1BDE6: 0c4200c8               cmpi.w      #$c8, d2
$1BDEA: 6c0000f0               bge.w       $1bedc
$1BDEE: 3602                   move.w      d2, d3
$1BDF0: d646                   add.w       d6, d3
$1BDF2: 0c4300c9               cmpi.w      #$c9, d3
$1BDF6: 6d000008               blt.w       $1be00
$1BDFA: 3c3c00c8               move.w      #$c8, d6
$1BDFE: 9c42                   sub.w       d2, d6
$1BE00: 5346                   subq.w      #$1, d6
$1BE02: 3602                   move.w      d2, d3
$1BE04: c4fc00a0               mulu.w      #$a0, d2
$1BE08: 024100f8               andi.w      #$f8, d1
$1BE0C: 3a01                   move.w      d1, d5
$1BE0E: e44d                   lsr.w       #$2, d5
$1BE10: d445                   add.w       d5, d2
$1BE12: 02427ffe               andi.w      #$7ffe, d2
$1BE16: d3c2                   adda.l      d2, a1
$1BE18: 93fc00000004           suba.l      #$4, a1
$1BE1E: bafc0000               cmpa.w      #$0, a5
$1BE22: 66000038               bne.w       $1be5c
$1BE26: 49f900019696           lea.l       $19696.l, a4
$1BE2C: 0c410010               cmpi.w      #$10, d1
$1BE30: 6c000012               bge.w       $1be44
$1BE34: 49f90001969a           lea.l       $1969a.l, a4
$1BE3A: 0c410008               cmpi.w      #$8, d1
$1BE3E: 6d00009c               blt.w       $1bedc
$1BE42: 602c                   bra.b       $1be70
$1BE44: 0c4100a8               cmpi.w      #$a8, d1
$1BE48: 6d000026               blt.w       $1be70
$1BE4C: 49f90001969e           lea.l       $1969e.l, a4
$1BE52: 0c4100b0               cmpi.w      #$b0, d1
$1BE56: 6c000084               bge.w       $1bedc
$1BE5A: 6014                   bra.b       $1be70
$1BE5C: 04430010               subi.w      #$10, d3
$1BE60: c6fc0028               mulu.w      #$28, d3
$1BE64: e449                   lsr.w       #$2, d1
$1BE66: d243                   add.w       d3, d1
$1BE68: 49f90001a324           lea.l       $1a324.l, a4
$1BE6E: d8c1                   adda.w      d1, a4
$1BE70: 2009                   move.l      a1, d0
$1BE72: 028000007ffe           andi.l      #$7ffe, d0
$1BE78: 80fc00a0               divu.w      #$a0, d0
$1BE7C: 2200                   move.l      d0, d1
$1BE7E: c0fc0028               mulu.w      #$28, d0
$1BE82: 4841                   swap        d1
$1BE84: d041                   add.w       d1, d0
$1BE86: 2279000096cc           movea.l     $96cc.l, a1
$1BE8C: 2479000096d0           movea.l     $96d0.l, a2
$1BE92: d3c0                   adda.l      d0, a1
$1BE94: d5c0                   adda.l      d0, a2
$1BE96: 4282                   clr.l       d2
$1BE98: 4283                   clr.l       d3
$1BE9A: 7000                   moveq       #$0, d0
$1BE9C: 3010                   move.w      (a0), d0
$1BE9E: 80680028               or.w        $28(a0), d0
$1BEA2: 80680050               or.w        $50(a0), d0
$1BEA6: 80680078               or.w        $78(a0), d0
$1BEAA: 4840                   swap        d0
$1BEAC: 2214                   move.l      (a4), d1
$1BEAE: d9cd                   adda.l      a5, a4
$1BEB0: eeb8                   ror.l       d7, d0
$1BEB2: c081                   and.l       d1, d0
$1BEB4: 2800                   move.l      d0, d4
$1BEB6: 2011                   move.l      (a1), d0
$1BEB8: 2212                   move.l      (a2), d1
$1BEBA: c084                   and.l       d4, d0
$1BEBC: c284                   and.l       d4, d1
$1BEBE: 8480                   or.l        d0, d2
$1BEC0: 8681                   or.l        d1, d3
$1BEC2: 43e90028               lea.l       $28(a1), a1
$1BEC6: 45ea0028               lea.l       $28(a2), a2
$1BECA: 41e800a0               lea.l       $a0(a0), a0
$1BECE: 51ceffca               dbra        d6, $1be9a
$1BED2: 2002                   move.l      d2, d0
$1BED4: 2203                   move.l      d3, d1
$1BED6: 8682                   or.l        d2, d3
$1BED8: 6600000c               bne.w       $1bee6
$1BEDC: 4cdf7fff               movem.l     (a7)+, d0-d7/a0-a6
$1BEE0: 7000                   moveq       #$0, d0
$1BEE2: 7200                   moveq       #$0, d1
$1BEE4: 6008                   bra.b       $1beee
$1BEE6: 241f                   move.l      (a7)+, d2
$1BEE8: 241f                   move.l      (a7)+, d2
$1BEEA: 4cdf7ffc               movem.l     (a7)+, d2-d7/a0-a6
$1BEEE: 4e75                   rts         
