; (npl ui music qrcode) — Pure-Scheme QR Code (Version 1..6, Byte, EC-L) & RFC 1321 MD5.
; Zero external dependencies; renders NetEase QR login URLs natively on GPU canvas.
(define-library (npl ui music qrcode)
  (export qr-encode qr-size qr-module? md5-hex)
  (import (scheme base))
  (begin
    ;; ---- 32-bit unsigned bitwise helpers (R7RS portable) --------------
    (define MASK32 #xFFFFFFFF)
    (define (u32 x) (modulo x #x100000000))

    (define (u32-op a b fn)
      (let loop ((x (u32 a)) (y (u32 b)) (bit 1) (acc 0))
        (if (>= bit #x100000000)
            acc
            (let ((bx (modulo x 2)) (by (modulo y 2)))
              (loop (quotient x 2) (quotient y 2) (* bit 2)
                    (if (fn bx by) (+ acc bit) acc))))))

    (define (b-and a b) (u32-op a b (lambda (x y) (and (= x 1) (= y 1)))))
    (define (b-or  a b) (u32-op a b (lambda (x y) (or  (= x 1) (= y 1)))))
    (define (b-xor a b) (u32-op a b (lambda (x y) (not (= x y)))))
    (define (b-not a)   (- MASK32 (u32 a)))

    (define (shl a n) (u32 (* (u32 a) (expt 2 n))))
    (define (shr a n) (quotient (u32 a) (expt 2 n)))
    (define (rotl a n) (b-or (shl a n) (shr a (- 32 n))))

    ;; ---- RFC 1321 MD5 (32-char lowercase hex) -------------------------
    (define MD5-S
      #(7 12 17 22  7 12 17 22  7 12 17 22  7 12 17 22
        5  9 14 20  5  9 14 20  5  9 14 20  5  9 14 20
        4 11 16 23  4 11 16 23  4 11 16 23  4 11 16 23
        6 10 15 21  6 10 15 21  6 10 15 21  6 10 15 21))

    (define MD5-K
      #(#xd76aa478 #xe8c7b756 #x242070db #xc1bdceee
        #xf57c0faf #x4787c62a #xa8304613 #xfd469501
        #x698098d8 #x8b44f7af #xffff5bb1 #x895cd7be
        #x6b901122 #xfd987193 #xa679438e #x49b40821
        #xf61e2562 #xc040b340 #x265e5a51 #xe9b6c7aa
        #xd62f105d #x02441453 #xd8a1e681 #xe7d3fbc8
        #x21e1cde6 #xc33707d6 #xf4d50d87 #x455a14ed
        #xa9e3e905 #xfcefa3f8 #x676f02d9 #x8d2a4c8a
        #xfffa3942 #x8771f681 #x6d9d6122 #xfde5380c
        #xa4beea44 #x4bdecfa9 #xf6bb4b60 #xbebfbc70
        #x289b7ec6 #xeaa127fa #xd4ef3085 #x04881d05
        #xd9d4d039 #xe6db99e5 #x1fa27cf8 #xc4ac5665
        #xf4292244 #x432aff97 #xab9423a7 #xfc93a039
        #x655b59c3 #x8f0ccc92 #xffeff47d #x85845dd1
        #x6fa87e4f #xfe2ce6e0 #xa3014314 #x4e0811a1
        #xf7537e82 #xbd3af235 #x2ad7d2bb #xeb86d391))

    (define HEX-CHARS "0123456789abcdef")

    (define (u32->le-hex v)
      (let ((out (make-string 8 #\0)))
        (let loop ((b 0) (val (u32 v)))
          (if (< b 4)
              (let ((byte (modulo val 256)))
                (string-set! out (* b 2) (string-ref HEX-CHARS (quotient byte 16)))
                (string-set! out (+ (* b 2) 1) (string-ref HEX-CHARS (modulo byte 16)))
                (loop (+ b 1) (quotient val 256)))))
        out))

    (define (md5-hex str)
      (let* ((raw (string->utf8 str))
             (orig-len (bytevector-length raw))
             (bit-len (* orig-len 8))
             (rem (modulo (+ orig-len 1) 64))
             (pad-zeros (modulo (- 56 rem) 64))
             (total (+ orig-len 1 pad-zeros 8))
             (msg (make-bytevector total 0)))
        (bytevector-copy! msg 0 raw 0 orig-len)
        (bytevector-u8-set! msg orig-len #x80)
        (let loop ((i 0) (bl bit-len))
          (if (< i 8)
              (begin
                (bytevector-u8-set! msg (+ (- total 8) i) (modulo bl 256))
                (loop (+ i 1) (quotient bl 256)))))
        (let ((a0 #x67452301) (b0 #xefcdab89) (c0 #x98badcfe) (d0 #x10325476)
              (m (make-vector 16 0)))
          (let blk ((off 0))
            (if (< off total)
                (begin
                  (let wloop ((j 0))
                    (if (< j 16)
                        (let ((idx (+ off (* j 4))))
                          (vector-set! m j
                            (+ (bytevector-u8-ref msg idx)
                               (* (bytevector-u8-ref msg (+ idx 1)) 256)
                               (* (bytevector-u8-ref msg (+ idx 2)) 65536)
                               (* (bytevector-u8-ref msg (+ idx 3)) 16777216)))
                          (wloop (+ j 1)))))
                  (let rloop ((i 0) (A a0) (B b0) (C c0) (D d0))
                    (if (< i 64)
                        (let-values (((f g)
                                      (cond
                                        ((< i 16) (values (b-or (b-and B C) (b-and (b-not B) D)) i))
                                        ((< i 32) (values (b-or (b-and D B) (b-and (b-not D) C)) (modulo (+ (* 5 i) 1) 16)))
                                        ((< i 48) (values (b-xor (b-xor B C) D) (modulo (+ (* 3 i) 5) 16)))
                                        (else     (values (b-xor C (b-or B (b-not D))) (modulo (* 7 i) 16))))))
                          (let* ((f2 (u32 (+ f A (vector-ref MD5-K i) (vector-ref m g))))
                                 (nb (u32 (+ B (rotl f2 (vector-ref MD5-S i))))))
                            (rloop (+ i 1) D nb B C)))
                        (begin
                          (set! a0 (u32 (+ a0 A)))
                          (set! b0 (u32 (+ b0 B)))
                          (set! c0 (u32 (+ c0 C)))
                          (set! d0 (u32 (+ d0 D))))))
                  (blk (+ off 64)))))
          (string-append (u32->le-hex a0) (u32->le-hex b0)
                         (u32->le-hex c0) (u32->le-hex d0)))))

    ;; ---- QR Code Encoder (Version 1..6, Byte mode, EC Level L) --------
    ;; Each entry: (version size total-data-bytes ec-per-block align-pos)
    (define QR-VERSIONS
      '((1 21  19  7 #f)
        (2 25  34 10 18)
        (3 29  55 15 22)
        (4 33  80 20 26)
        (5 37 108 26 30)
        (6 41 136 18 34))) ; v6 uses 2 blocks of 68 data + 18 ec

    ;; GF(256) with primitive polynomial 0x11d
    (define GF-EXP (make-vector 512 0))
    (define GF-LOG (make-vector 256 0))
    (let loop ((i 0) (v 1))
      (if (< i 255)
          (begin
            (vector-set! GF-EXP i v)
            (vector-set! GF-EXP (+ i 255) v)
            (vector-set! GF-LOG v i)
            (let ((nv (* v 2)))
              (loop (+ i 1) (if (>= nv 256) (b-xor nv #x11d) nv))))))
    (vector-set! GF-EXP 510 (vector-ref GF-EXP 0))
    (vector-set! GF-EXP 511 (vector-ref GF-EXP 1))

    (define (gf-mul a b)
      (if (or (= a 0) (= b 0)) 0
          (vector-ref GF-EXP (+ (vector-ref GF-LOG a) (vector-ref GF-LOG b)))))

    (define (rs-generator deg)
      (let loop ((i 0) (poly '(1)))
        (if (>= i deg)
            (list->vector poly)
            (let ((root (vector-ref GF-EXP i)))
              (let ((n (length poly))
                    (res (make-vector (+ (length poly) 1) 0)))
                (let p-loop ((j 0) (xs poly))
                  (if (pair? xs)
                      (begin
                        (vector-set! res j (b-xor (vector-ref res j) (car xs)))
                        (vector-set! res (+ j 1)
                          (b-xor (vector-ref res (+ j 1)) (gf-mul (car xs) root)))
                        (p-loop (+ j 1) (cdr xs)))))
                (loop (+ i 1) (vector->list res)))))))

    (define (rs-remainder data start len ec-len)
      (let ((gen (rs-generator ec-len))
            (rem (make-vector ec-len 0)))
        (let loop ((i 0))
          (if (< i len)
              (let ((factor (b-xor (bytevector-u8-ref data (+ start i)) (vector-ref rem 0))))
                (let shift ((j 0))
                  (if (< j (- ec-len 1))
                      (begin
                        (vector-set! rem j (vector-ref rem (+ j 1)))
                        (shift (+ j 1)))))
                (vector-set! rem (- ec-len 1) 0)
                (if (not (= factor 0))
                    (let mloop ((j 0))
                      (if (< j ec-len)
                          (begin
                            (vector-set! rem j
                              (b-xor (vector-ref rem j)
                                     (gf-mul (vector-ref gen (+ j 1)) factor)))
                            (mloop (+ j 1))))))
                (loop (+ i 1)))))
        rem))

    (define (pick-version data-len)
      (let loop ((vs QR-VERSIONS))
        (cond
          ((null? vs) #f)
          ;; 4-bit mode + 8-bit len = 12 bits -> 2 bytes overhead
          ((<= (+ data-len 2) (list-ref (car vs) 2)) (car vs))
          (else (loop (cdr vs))))))

    (define (qr-size qr) (car qr))
    (define (qr-module? qr r c)
      (let ((sz (car qr)))
        (and (>= r 0) (< r sz) (>= c 0) (< c sz)
             (= (bytevector-u8-ref (cdr qr) (+ (* r sz) c)) 1))))

    (define (qr-encode text)
      (let* ((raw (string->utf8 text))
             (n (bytevector-length raw))
             (spec (pick-version n)))
        (if (not spec)
            #f
            (let* ((ver (list-ref spec 0))
                   (sz (list-ref spec 1))
                   (data-cap (list-ref spec 2))
                   (ec-len (list-ref spec 3))
                   (align-pos (list-ref spec 4))
                   (data-bv (make-bytevector data-cap 0))
                   (bit-pos 0))
              (define (push-bits val width)
                (let loop ((k (- width 1)))
                  (if (>= k 0)
                      (let* ((b (modulo (quotient val (expt 2 k)) 2))
                             (byte-i (quotient bit-pos 8))
                             (bit-i (- 7 (modulo bit-pos 8))))
                        (if (= b 1)
                            (bytevector-u8-set! data-bv byte-i
                              (b-or (bytevector-u8-ref data-bv byte-i) (expt 2 bit-i))))
                        (set! bit-pos (+ bit-pos 1))
                        (loop (- k 1))))))
              ;; Byte mode (0100), 8-bit char count, payload, terminator
              (push-bits 4 4)
              (push-bits n 8)
              (let loop ((i 0))
                (if (< i n)
                    (begin (push-bits (bytevector-u8-ref raw i) 8) (loop (+ i 1)))))
              (push-bits 0 (min 4 (- (* data-cap 8) bit-pos)))
              (let ((pad-bits (modulo (- 8 (modulo bit-pos 8)) 8)))
                (if (> pad-bits 0) (push-bits 0 pad-bits)))
              (let pad ((i (quotient bit-pos 8)) (toggle #t))
                (if (< i data-cap)
                    (begin
                      (bytevector-u8-set! data-bv i (if toggle #xEC #x11))
                      (pad (+ i 1) (not toggle)))))
              ;; Build final codeword stream (v1..v5: 1 block; v6: 2 interleaved blocks)
              (let* ((blocks (if (= ver 6) 2 1))
                     (blk-data (quotient data-cap blocks))
                     (total-cw (+ data-cap (* blocks ec-len)))
                     (cw (make-bytevector total-cw 0))
                     (ecs (let loop ((b 0) (acc '()))
                            (if (>= b blocks) (reverse acc)
                                (loop (+ b 1)
                                      (cons (rs-remainder data-bv (* b blk-data) blk-data ec-len) acc))))))
                (let ((out-i 0))
                  (let dloop ((i 0))
                    (if (< i blk-data)
                        (begin
                          (let bloop ((b 0))
                            (if (< b blocks)
                                (begin
                                  (bytevector-u8-set! cw out-i
                                    (bytevector-u8-ref data-bv (+ (* b blk-data) i)))
                                  (set! out-i (+ out-i 1))
                                  (bloop (+ b 1)))))
                          (dloop (+ i 1)))))
                  (let eloop ((i 0))
                    (if (< i ec-len)
                        (begin
                          (let bloop ((b 0))
                            (if (< b blocks)
                                (begin
                                  (bytevector-u8-set! cw out-i
                                    (vector-ref (list-ref ecs b) i))
                                  (set! out-i (+ out-i 1))
                                  (bloop (+ b 1)))))
                          (eloop (+ i 1))))))
                ;; Matrix & function mask
                (let ((grid (make-bytevector (* sz sz) 0))
                      (func (make-bytevector (* sz sz) 0)))
                  (define (set-fn! r c dark?)
                    (if (and (>= r 0) (< r sz) (>= c 0) (< c sz))
                        (let ((idx (+ (* r sz) c)))
                          (bytevector-u8-set! grid idx (if dark? 1 0))
                          (bytevector-u8-set! func idx 1))))
                  (define (draw-finder r0 c0)
                    (let rloop ((dr -1))
                      (if (<= dr 7)
                          (begin
                            (let cloop ((dc -1))
                              (if (<= dc 7)
                                  (let* ((ad (max (abs (- dr 3)) (abs (- dc 3))))
                                         (dark? (and (>= dr 0) (<= dr 6) (>= dc 0) (<= dc 6)
                                                     (or (= ad 3) (<= ad 1)))))
                                    (set-fn! (+ r0 dr) (+ c0 dc) dark?)
                                    (cloop (+ dc 1)))))
                            (rloop (+ dr 1))))))
                  (draw-finder 0 0)
                  (draw-finder 0 (- sz 7))
                  (draw-finder (- sz 7) 0)
                  ;; Timing patterns
                  (let tloop ((i 8))
                    (if (< i (- sz 8))
                        (begin
                          (set-fn! 6 i (= (modulo i 2) 0))
                          (set-fn! i 6 (= (modulo i 2) 0))
                          (tloop (+ i 1)))))
                  ;; Alignment pattern (v2..v6)
                  (if align-pos
                      (let rloop ((dr -2))
                        (if (<= dr 2)
                            (begin
                              (let cloop ((dc -2))
                                (if (<= dc 2)
                                    (let ((d (max (abs dr) (abs dc))))
                                      (set-fn! (+ align-pos dr) (+ align-pos dc) (or (= d 2) (= d 0)))
                                      (cloop (+ dc 1)))))
                              (rloop (+ dr 1))))))
                  ;; Format info bits for EC-L (01) + Mask 0 (000): 15-bit BCH = 0x77C4
                  ;; Bits from MSB (bit 14) to LSB (bit 0)
                  (let ((fmt #x77C4))
                    (define (fbit k) (= (modulo (quotient fmt (expt 2 k)) 2) 1))
                    (let ((coords1 '((8 0) (8 1) (8 2) (8 3) (8 4) (8 5) (8 7) (8 8)
                                     (7 8) (5 8) (4 8) (3 8) (2 8) (1 8) (0 8))))
                      (let floop ((i 0) (cs coords1))
                        (if (pair? cs)
                            (begin
                              (set-fn! (car (car cs)) (cadr (car cs)) (fbit (- 14 i)))
                              (floop (+ i 1) (cdr cs))))))
                    (let floop ((i 0))
                      (if (< i 7)
                          (begin
                            (set-fn! (- sz 1 i) 8 (fbit (- 14 i)))
                            (floop (+ i 1)))))
                    (set-fn! (- sz 8) 8 #t) ; dark module
                    (let floop ((i 0))
                      (if (< i 8)
                          (begin
                            (set-fn! 8 (+ (- sz 8) i) (fbit (- 7 i)))
                            (floop (+ i 1))))))
                  ;; Place data bits in zigzag columns with Mask 0: (r + c) mod 2 == 0
                  (let ((bidx 0) (total-bits (* total-cw 8)))
                    (let col-loop ((right (- sz 1)) (up? #t))
                      (if (>= right 1)
                          (let ((col (if (= right 6) (- right 1) right)))
                            (let row-loop ((step 0))
                              (if (< step sz)
                                  (let ((r (if up? (- sz 1 step) step)))
                                    (let sub ((dx 0))
                                      (if (< dx 2)
                                          (let* ((c (- col dx))
                                                 (idx (+ (* r sz) c)))
                                            (if (= (bytevector-u8-ref func idx) 0)
                                                (let* ((bit (if (< bidx total-bits)
                                                                (let ((by (bytevector-u8-ref cw (quotient bidx 8)))
                                                                      (sh (- 7 (modulo bidx 8))))
                                                                  (modulo (quotient by (expt 2 sh)) 2))
                                                                0))
                                                       (masked (if (= (modulo (+ r c) 2) 0) (- 1 bit) bit)))
                                                  (bytevector-u8-set! grid idx masked)
                                                  (set! bidx (+ bidx 1))))
                                            (sub (+ dx 1)))))
                                    (row-loop (+ step 1)))))
                            (col-loop (- col 2) (not up?))))))
                  (cons sz grid)))))))))
