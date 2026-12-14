;; Microsoft Zune 4.8 Style Network Music Player for NetEase Cloud Music (music.163.com)
;; Powered by NPL UI (wgpu-native 120Hz) + FFmpeg (libavcodec / libavformat).
;;
;; Interactive run:
;;   NPL_NATIVE_LINK=shared npl --locked run zune-music-player
;; Headless PNG preview:
;;   NPL_NATIVE_LINK=shared npl --locked run zune-music-player --headless-png zune.png --view nowplaying --theme dark

(import (scheme base)
        (scheme file)
        (scheme inexact)
        (scheme process-context)
        (scheme write)
        (npl ui)
        (npl ui native)
        (npl ui signal)
        (npl ui scene)
        (npl ui async)
        (npl ui anim)
        (npl ui draw)
        (npl ui canvas)
        (npl ui path)
        (npl ui theme)
        (npl ui text-edit)
        (npl ui primitives)
        (npl ui components)
        (npl ui music netease)
        (npl thread virtual))

;; ---- Zune 4.8 Design Tokens (Orangenta + Metro Typography) ------------
;; Signature Zune Orangenta gradient: #F36F21 (Zune Orange) -> #ED008C (Zune Magenta)
(define ZUNE-ORANGE  #xF36F21FF)
(define ZUNE-MAGENTA #xED008CFF)
(define ZUNE-PINK    #xE6007EFF)

(define (zune-palette dark?)
  (if dark?
      (list (cons 'bg         #x0E0E11FF)
            (cons 'surface    #x17171CFF)
            (cons 'surface-hi #x222229FF)
            (cons 'hover      #x2A2A34FF)
            (cons 'border     #x2B2B35FF)
            (cons 'text       #xF4F4F6FF)
            (cons 'muted      #x8B8B99FF)
            (cons 'subtle     #x4B4B58FF)
            (cons 'watermark  #xFFFFFF0D)
            (cons 'bar-bg     #x121216FF))
      (list (cons 'bg         #xFFFFFFFF)
            (cons 'surface    #xF4F4F6FF)
            (cons 'surface-hi #xEAEAEFFF)
            (cons 'hover      #xE2E2E8FF)
            (cons 'border     #xDCDCE2FF)
            (cons 'text       #x141418FF)
            (cons 'muted      #x767684FF)
            (cons 'subtle     #xB6B6C2FF)
            (cons 'watermark  #x0000000A)
            (cons 'bar-bg     #xF8F8FAFF))))

(define (zcol dark-sig key)
  (let ((p (assq key (zune-palette (signal-get dark-sig)))))
    (if p (cdr p) #xFFFFFFFF)))

(define (zune-accent-for-idx idx)
  (let ((pal (vector #xED008CFF #xF36F21FF #x8C2D9CFF #x00A4EFFF
                     #xD83B01FF #xB4009EFF #x107C10FF #x008272FF)))
    (vector-ref pal (modulo idx (vector-length pal)))))

(define (format-sec sec)
  (ncm-format-ms (* (max 0.0 sec) 1000.0)))

;; ---- Minimal PNG writer for --headless-png verification ---------------
(define crc32-tables #f)
(define (ensure-crc32-tables!)
  (if (not crc32-tables)
      (let ((xor8 (make-bytevector 65536 0))
            (t0 (make-bytevector 256 0))
            (t1 (make-bytevector 256 0))
            (t2 (make-bytevector 256 0))
            (t3 (make-bytevector 256 0)))
        (let a-loop ((a 0))
          (if (< a 256)
              (let b-loop ((b 0))
                (if (< b 256)
                    (let x-loop ((aa a) (bb b) (m 1) (acc 0))
                      (if (>= m 256)
                          (begin
                            (bytevector-u8-set! xor8 (+ (* a 256) b) acc)
                            (b-loop (+ b 1)))
                          (x-loop (quotient aa 2) (quotient bb 2) (* m 2)
                                  (+ acc (if (= (modulo aa 2) (modulo bb 2)) 0 m)))))
                    (a-loop (+ a 1))))))
        (let i-loop ((i 0))
          (if (< i 256)
              (let bit ((k 0) (v i))
                (if (= k 8)
                    (begin
                      (bytevector-u8-set! t0 i (modulo v 256))
                      (bytevector-u8-set! t1 i (modulo (quotient v 256) 256))
                      (bytevector-u8-set! t2 i (modulo (quotient v 65536) 256))
                      (bytevector-u8-set! t3 i (modulo (quotient v 16777216) 256))
                      (i-loop (+ i 1)))
                    (let ((odd (= (modulo v 2) 1))
                          (h (quotient v 2)))
                      (bit (+ k 1)
                           (if odd
                               (let ((b0 (bytevector-u8-ref xor8 (+ (* (modulo h 256) 256) #x20)))
                                     (b1 (bytevector-u8-ref xor8 (+ (* (modulo (quotient h 256) 256) 256) #x83)))
                                     (b2 (bytevector-u8-ref xor8 (+ (* (modulo (quotient h 65536) 256) 256) #xB8)))
                                     (b3 (bytevector-u8-ref xor8 (+ (* (modulo (quotient h 16777216) 256) 256) #xED))))
                                 (+ b0 (* b1 256) (* b2 65536) (* b3 16777216)))
                               h)))))))
        (set! crc32-tables (vector xor8 t0 t1 t2 t3))))
  crc32-tables)

(define (crc32-bytes bv start len)
  (let* ((tbl (ensure-crc32-tables!))
         (xor8 (vector-ref tbl 0))
         (t0 (vector-ref tbl 1))
         (t1 (vector-ref tbl 2))
         (t2 (vector-ref tbl 3))
         (t3 (vector-ref tbl 4))
         (end (+ start len)))
    (let loop ((i start) (c0 255) (c1 255) (c2 255) (c3 255))
      (if (>= i end)
          (+ (- 255 c0)
             (* (- 255 c1) 256)
             (* (- 255 c2) 65536)
             (* (- 255 c3) 16777216))
          (let* ((idx (bytevector-u8-ref xor8 (+ (* c0 256) (bytevector-u8-ref bv i))))
                 (nc0 (bytevector-u8-ref xor8 (+ (* c1 256) (bytevector-u8-ref t0 idx))))
                 (nc1 (bytevector-u8-ref xor8 (+ (* c2 256) (bytevector-u8-ref t1 idx))))
                 (nc2 (bytevector-u8-ref xor8 (+ (* c3 256) (bytevector-u8-ref t2 idx))))
                 (nc3 (bytevector-u8-ref t3 idx)))
            (loop (+ i 1) nc0 nc1 nc2 nc3))))))

(define (write-be32 port n)
  (write-u8 (modulo (quotient n 16777216) 256) port)
  (write-u8 (modulo (quotient n 65536) 256) port)
  (write-u8 (modulo (quotient n 256) 256) port)
  (write-u8 (modulo n 256) port))

(define (write-png-chunk port type-str data)
  (let* ((len (bytevector-length data))
         (tb (string->utf8 type-str))
         (buf (make-bytevector (+ 4 len) 0)))
    (bytevector-copy! buf 0 tb 0 4)
    (bytevector-copy! buf 4 data 0 len)
    (write-be32 port len)
    (write-bytevector buf port)
    (write-be32 port (crc32-bytes buf 0 (+ 4 len)))))

(define (write-headless-png path pw ph rgba)
  (let* ((row-bytes (+ 1 (* pw 4)))
         (raw (make-bytevector (* ph row-bytes) 0)))
    (let loop ((y 0))
      (if (< y ph)
          (begin
            (bytevector-u8-set! raw (* y row-bytes) 0)
            (bytevector-copy! raw (+ (* y row-bytes) 1)
                              rgba (* y pw 4) (* (+ y 1) pw 4))
            (loop (+ y 1)))))
    (let ((adler
           (let loop ((i 0) (s1 1) (s2 0))
             (if (>= i (bytevector-length raw))
                 (+ (* s2 65536) s1)
                 (let* ((ns1 (modulo (+ s1 (bytevector-u8-ref raw i)) 65521))
                        (ns2 (modulo (+ s2 ns1) 65521)))
                   (loop (+ i 1) ns1 ns2))))))
      (let* ((total (bytevector-length raw))
             (blocks (max 1 (quotient (+ total 65534) 65535)))
             (zlen (+ 2 (* blocks 5) total 4))
             (zbuf (make-bytevector zlen 0)))
        (bytevector-u8-set! zbuf 0 #x78)
        (bytevector-u8-set! zbuf 1 #x01)
        (let loop ((off 0) (zoff 2))
          (if (< off total)
              (let* ((chunk (min 65535 (- total off)))
                     (last? (>= (+ off chunk) total))
                     (nlen (- 65535 chunk)))
                (bytevector-u8-set! zbuf zoff (if last? 1 0))
                (bytevector-u8-set! zbuf (+ zoff 1) (modulo chunk 256))
                (bytevector-u8-set! zbuf (+ zoff 2) (quotient chunk 256))
                (bytevector-u8-set! zbuf (+ zoff 3) (modulo nlen 256))
                (bytevector-u8-set! zbuf (+ zoff 4) (quotient nlen 256))
                (bytevector-copy! zbuf (+ zoff 5) raw off (+ off chunk))
                (loop (+ off chunk) (+ zoff 5 chunk)))))
        (let ((tail (- zlen 4)))
          (bytevector-u8-set! zbuf tail (modulo (quotient adler 16777216) 256))
          (bytevector-u8-set! zbuf (+ tail 1) (modulo (quotient adler 65536) 256))
          (bytevector-u8-set! zbuf (+ tail 2) (modulo (quotient adler 256) 256))
          (bytevector-u8-set! zbuf (+ tail 3) (modulo adler 256)))
        (let ((port (open-binary-output-file path))
              (ihdr (make-bytevector 13 0)))
          (write-bytevector #u8(137 80 78 71 13 10 26 10) port)
          (bytevector-u8-set! ihdr 0 (modulo (quotient pw 16777216) 256))
          (bytevector-u8-set! ihdr 1 (modulo (quotient pw 65536) 256))
          (bytevector-u8-set! ihdr 2 (modulo (quotient pw 256) 256))
          (bytevector-u8-set! ihdr 3 (modulo pw 256))
          (bytevector-u8-set! ihdr 4 (modulo (quotient ph 16777216) 256))
          (bytevector-u8-set! ihdr 5 (modulo (quotient ph 65536) 256))
          (bytevector-u8-set! ihdr 6 (modulo (quotient ph 256) 256))
          (bytevector-u8-set! ihdr 7 (modulo ph 256))
          (bytevector-u8-set! ihdr 8 8)
          (bytevector-u8-set! ihdr 9 6)
          (write-png-chunk port "IHDR" ihdr)
          (write-png-chunk port "IDAT" zbuf)
          (write-png-chunk port "IEND" #u8())
          (close-port port))))))
;; ---- Zune Music Player Application ------------------------------------
(define (build-zune-player initial-view initial-dark? live-fetch?)
  (let* ((dark-sig        (make-signal initial-dark?))
         (view-sig        (make-signal initial-view))    ; 'quickplay | 'collection | 'nowplaying
         (tracks-sig      (make-signal (ncm-demo-tracks)))
         (chart-name-sig  (make-signal "热歌榜 · HOT 50"))
         (selected-artist (make-signal "ALL ARTISTS"))
         (current-idx-sig (make-signal 0))
         (playing-sig     (make-signal #f))
         (pos-sec-sig     (make-signal 48.0))
         (dur-sec-sig     (make-signal 269.0))
         (vol-sig         (make-signal 0.85))
         (shuffle-sig     (make-signal #f))
         (repeat-sig      (make-signal 'all))            ; 'off | 'all | 'one
         (liked-ids-sig   (make-signal '(186016 65766)))
         (status-sig      (make-signal (if (ui-media-available?)
                                           "FFmpeg Audio Ready · music.163.com"
                                           "FFmpeg unavailable (UI Preview Mode)")))
         (lyrics-sig      (make-signal
                            '((0.0  . "故事的小黄花 从出生那年就飘着")
                              (18.0 . "童年的荡秋千 随记忆一直晃到现在")
                              (34.0 . "Re So So Si Do Si La So La Si Si Si Si La Si La So")
                              (47.0 . "吹着前奏望着天空 我想起花瓣试着掉落")
                              (62.0 . "为你翘课的那一天 花落的那一天")
                              (76.0 . "教室的那一间 我怎么看不见")
                              (90.0 . "消失的下雨天 我好想再淋一遍"))))
         (cover-id-sig    (make-signal -1))
         (spectrum-sig    (make-signal (vector 0.25 0.45 0.72 0.85 0.62 0.78 0.90 0.55
                                               0.68 0.82 0.60 0.48 0.74 0.52 0.35 0.22)))
         (search-buf      (make-text-buffer "" #f))
         (audio-handle    -1)
         (status-bv       (make-bytevector 92 0))
         (pivot-dir-sig   (make-signal 1.0)))

    (define (pivot-rank sym)
      (cond ((eq? sym 'quickplay) 0)
            ((eq? sym 'collection) 1)
            (else 2)))

    (define (switch-view! next-sym)
      (let ((cur (untrack (lambda () (signal-get view-sig)))))
        (if (not (eq? cur next-sym))
            (begin
              (signal-set! pivot-dir-sig
                (if (>= (pivot-rank next-sym) (pivot-rank cur)) 1.0 -1.0))
              (signal-set! view-sig next-sym)))))

    ;; Zune 4.8 Metro deceleration curve & tactile springs (skipped in headless 1-frame PNG)
    (define zune-metro-decel '(transform tween 0.26 0.10 0.90 0.20 1.00))
    (define zune-spring-snappy '(transform spring 460.0 30.0))
    (define zune-spring-smooth '(transform spring 300.0 25.0))

    (define (zune-enter dx dy sc tr)
      (if live-fetch?
          `(initial ((translate-x ,dx) (translate-y ,dy) (scale ,sc) (opacity 0.0))
            animate ((translate-x 0.0) (translate-y 0.0) (scale 1.0) (opacity 1.0))
            transition (,tr))
          '()))

    ;; Live 3-bar mini equalizer driven by FFmpeg PCM spectrum
    (define (zune-mini-eq)
      (canvas 20 18
        (lambda (p _w _h)
          (let* ((pl (signal-get playing-sig))
                 (sp (signal-get spectrum-sig))
                 (b0 (if pl (max 4.0 (* 16.0 (vector-ref sp 1))) 7.0))
                 (b1 (if pl (max 5.0 (* 17.0 (vector-ref sp 5))) 13.0))
                 (b2 (if pl (max 4.0 (* 16.0 (vector-ref sp 10))) 9.0)))
            (painter-quad! p 2.0 (- 18.0 b0) 3.0 b0 #xFFFFFFFF 0.0)
            (painter-quad! p 8.0 (- 18.0 b1) 3.0 b1 #xFFFFFFFF 0.0)
            (painter-quad! p 14.0 (- 18.0 b2) 3.0 b2 #xFFFFFFFF 0.0)))))

    (define (current-track)
      (let* ((ts (signal-get tracks-sig))
             (idx (signal-get current-idx-sig)))
        (if (and (pair? ts) (>= idx 0) (< idx (length ts)))
            (list-ref ts idx)
            (car (ncm-demo-tracks)))))

    (define (stop-audio!)
      (if (> audio-handle 0)
          (begin
            (ui-audio-close audio-handle)
            (set! audio-handle -1))))

    (define (play-track-at! idx)
      (let* ((ts (untrack (lambda () (signal-get tracks-sig))))
             (n (length ts)))
        (if (> n 0)
            (let* ((safe-idx (modulo idx n))
                   (tr (list-ref ts safe-idx))
                   (tid (ncm-track-id tr)))
              (signal-set! current-idx-sig safe-idx)
              (signal-set! pos-sec-sig 0.0)
              (signal-set! dur-sec-sig (/ (inexact (max 1000 (ncm-track-duration-ms tr))) 1000.0))
              (signal-set! status-sig (string-append "Loading " (ncm-track-title tr) " from music.163.com..."))
              (stop-audio!)
              ;; Async resolve URL + lyrics + cover art without blocking 120Hz UI
              (ui-spawn-async
                (lambda ()
                  (let ((url (ncm-song-url tid))
                        (lrc (ncm-lyrics tid))
                        (cid (ncm-fetch-cover-image (ncm-track-cover-url tr) 260)))
                    (ui-enqueue-main!
                      (lambda ()
                        (if (pair? lrc) (signal-set! lyrics-sig lrc))
                        (if (> cid 0) (signal-set! cover-id-sig cid))
                        (if (ui-media-available?)
                            (if (and (string? url) (> (string-length url) 8))
                                (let ((h (ui-audio-open url)))
                                  (if (> h 0)
                                      (begin
                                        (set! audio-handle h)
                                        (ui-audio-set-volume h (untrack (lambda () (signal-get vol-sig))))
                                        (signal-set! playing-sig #t)
                                        (signal-set! status-sig
                                          (string-append "Streaming · " (ncm-track-artist tr) " — " (ncm-track-title tr))))
                                      (begin
                                        (signal-set! playing-sig #f)
                                        (signal-set! status-sig "Stream open failed (network error)"))))
                                (begin
                                  (signal-set! playing-sig #f)
                                  (signal-set! status-sig
                                    (string-append "VIP / 版权受限，暂无免费音源 · " (ncm-track-title tr)))))
                            (signal-set! status-sig "Preview mode (FFmpeg not linked)"))))))
                #f)))))

    (define (toggle-play!)
      (if (> audio-handle 0)
          (if (untrack (lambda () (signal-get playing-sig)))
              (begin (ui-audio-pause audio-handle) (signal-set! playing-sig #f))
              (begin (ui-audio-play audio-handle) (signal-set! playing-sig #t)))
          (play-track-at! (untrack (lambda () (signal-get current-idx-sig))))))

    (define (next-track!)
      (play-track-at! (+ (untrack (lambda () (signal-get current-idx-sig))) 1)))

    (define (prev-track!)
      (play-track-at! (- (untrack (lambda () (signal-get current-idx-sig))) 1)))

    (define (load-chart! chart-id label)
      (signal-set! chart-name-sig label)
      (signal-set! status-sig (string-append "Fetching " label " from music.163.com..."))
      (ui-spawn-async
        (lambda ()
          (let ((ts (ncm-playlist chart-id 25)))
            (ui-enqueue-main!
              (lambda ()
                (if (pair? ts)
                    (begin
                      (signal-set! tracks-sig ts)
                      (signal-set! current-idx-sig 0)
                      (signal-set! status-sig
                        (string-append label " · " (number->string (length ts)) " tracks loaded")))
                    (signal-set! status-sig "Offline fallback catalog active"))))))
        #f))

    (define (run-search!)
      (let ((q (untrack (lambda () (text-buffer-text search-buf)))))
        (if (> (string-length q) 0)
            (begin
              (signal-set! status-sig (string-append "Searching music.163.com for \"" q "\"..."))
              (ui-spawn-async
                (lambda ()
                  (let ((ts (ncm-search q 20)))
                    (ui-enqueue-main!
                      (lambda ()
                        (if (pair? ts)
                            (begin
                              (signal-set! tracks-sig ts)
                              (signal-set! chart-name-sig (string-append "SEARCH · " q))
                              (signal-set! current-idx-sig 0)
                              (switch-view! 'collection)
                              (signal-set! status-sig
                                (string-append "Found " (number->string (length ts)) " tracks for \"" q "\"")))
                            (signal-set! status-sig "No results (or network unreachable)"))))))
                #f)))))


    ;; ---- Zune UI Building Blocks --------------------------------------
    (define (zune-pivot-item sym label)
      (pressable
        (lambda (_) (switch-view! sym))
        (lambda (h _a _f)
          `(box (direction column gap 4 padding (0 4)
                 while-hover ((translate-y -1.5))
                 while-tap ((scale 0.96))
                 transition (,zune-spring-snappy))
             (text (font-size 30.0 weight 300 wrap none
                    color ,(lambda ()
                             (cond
                               ((eq? (signal-get view-sig) sym) (zcol dark-sig 'text))
                               ((signal-get h) (zcol dark-sig 'muted))
                               (else (zcol dark-sig 'subtle)))))
                   ,label)
             (box (height 3
                   bg ,(lambda () (if (eq? (signal-get view-sig) sym) ZUNE-ORANGE 0))
                   bg2 ,(lambda () (if (eq? (signal-get view-sig) sym) ZUNE-MAGENTA 0))
                   grad-dir 1))))))

    (define (zune-cover-tile size track-fn)
      (canvas size size
        (lambda (p w h)
          (let* ((cid (signal-get cover-id-sig))
                 (idx (signal-get current-idx-sig))
                 (tr (track-fn)))
            (if (> cid 0)
                (painter-image! p cid 0.0 0.0 w h)
                (begin
                  ;; Procedural Zune Orangenta geometric cover sleeve
                  (painter-quad! p 0.0 0.0 w h (zune-accent-for-idx idx) 0.0)
                  (painter-quad! p 0.0 (* h 0.58) w (* h 0.42) #x00000044 0.0)
                  (painter-quad! p 0.0 0.0 6.0 h ZUNE-ORANGE 0.0)
                  (painter-text! p (ncm-track-title tr) 16.0 (- h 46.0)
                                 16.0 #xFFFFFFFF (- w 28.0))
                  (painter-text! p (ncm-track-artist tr) 16.0 (- h 24.0)
                                 12.0 #xFFFFFFCC (- w 28.0))))))))

    ;; ---- View 1: quickplay (Metro Tile Wall + Search) -----------------
    (define (build-quickplay-view)
      (let ((dir (untrack (lambda () (signal-get pivot-dir-sig)))))
      `(box (flex 1 direction column gap 20 padding (8 32 16 32)
             ,@(zune-enter (* 42.0 dir) 0.0 1.0 zune-metro-decel))
         ;; Top Search & Chart Bar
         (box (direction row align center gap 12)
           (box (width 360 height 36 direction row align center padding (0 10)
                 bg ,(lambda () (zcol dark-sig 'surface))
                 border-width 1.0 border-color ,(lambda () (zcol dark-sig 'border)))
             ,(ui-icon 9 14 (lambda () (zcol dark-sig 'muted)))
             (box (flex 1)
               ,(ui-text-input search-buf "search music.163.com (artist, song)..." #t)))
           ,(pressable (lambda (_) (run-search!))
              (lambda (h _a _f)
                `(box (height 36 padding (0 18) align center justify center
                       bg ,ZUNE-ORANGE bg2 ,ZUNE-MAGENTA grad-dir 1
                       while-hover ((scale 1.03))
                       while-tap ((scale 0.96))
                       transition (,zune-spring-snappy))
                   (text (font-size 12.0 weight 700 wrap none color #xFFFFFFFF)
                         "SEARCH 163"))))
           (box (flex 1))
           (text (font-size 11.0 weight 600 wrap none
                  color ,(lambda () (zcol dark-sig 'muted)))
                 ,(lambda () (signal-get status-sig))))

         ;; Asymmetric Zune Metro Tile Grid
         (box (flex 1 direction row gap 24)
           ;; Left Column: Featured Hero Tile + Quickplay Pins
           (box (width 320 direction column gap 12)
             (text (font-size 11.0 weight 700 wrap none
                    color ,(lambda () (zcol dark-sig 'muted)))
                   "FEATURED · NOW SPINNING")
             ,(pressable
                (lambda (_)
                  (switch-view! 'nowplaying)
                  (if (not (untrack (lambda () (signal-get playing-sig))))
                      (play-track-at! (untrack (lambda () (signal-get current-idx-sig))))))
                (lambda (h _a _f)
                  `(box (width 320 height 220 direction column justify space-between padding 20
                         bg ,ZUNE-ORANGE bg2 ,ZUNE-MAGENTA grad-dir 1
                         ,@(zune-enter 0.0 14.0 0.96 zune-spring-smooth)
                         while-hover ((scale 1.02) (translate-y -2.0))
                         while-tap ((scale 0.975)))
                     (box (direction row justify space-between align center)
                       (text (font-size 11.0 weight 700 wrap none color #xFFFFFFCC)
                             "NETEASE CLOUD MUSIC")
                       ,(zune-mini-eq))
                     (box (direction column gap 4)
                       (text (font-size 28.0 weight 300 wrap none color #xFFFFFFFF)
                             ,(lambda () (ncm-track-title (current-track))))
                       (text (font-size 14.0 weight 600 wrap none color #xFFFFFFDD)
                             ,(lambda () (string-append (ncm-track-artist (current-track))
                                                        " · "
                                                        (ncm-track-album (current-track)))))))))
             (text (font-size 11.0 weight 700 wrap none
                    color ,(lambda () (zcol dark-sig 'muted)))
                   "NETEASE CHARTS · 排行榜")
             (box (direction row flex-wrap wrap gap 8)
               ,@(map (lambda (entry)
                        (let ((cid (car entry))
                              (lbl (cadr entry))
                              (sub (list-ref entry 2))
                              (col (list-ref entry 3)))
                          (pressable
                            (lambda (_) (load-chart! cid lbl))
                            (lambda (h _a _f)
                              `(box (width 156 height 66 padding 10 direction column justify space-between
                                     bg ,col
                                     while-hover ((scale 1.03) (translate-y -2.0))
                                     while-tap ((scale 0.96))
                                     transition (,zune-spring-snappy))
                                 (text (font-size 13.0 weight 700 wrap none color #xFFFFFFFF) ,lbl)
                                 (text (font-size 10.0 weight 500 wrap none color #xFFFFFFCC) ,sub))))))
                      (list (list ncm-chart-hot      "热歌榜" "HOT 50"      #xED008CFF)
                            (list ncm-chart-new      "新歌榜" "NEW RELEASES" #xF36F21FF)
                            (list ncm-chart-soaring  "飙升榜" "SOARING"     #x6A1B9AFF)
                            (list ncm-chart-original "原创榜" "ORIGINAL"    #x0078D4FF)))))

           ;; Right Column: Live Playlist / Recent Tracks
           (box (flex 1 direction column gap 10)
             (box (direction row justify space-between align center)
               (text (font-size 11.0 weight 700 wrap none
                      color ,(lambda () (zcol dark-sig 'muted)))
                     ,(lambda () (signal-get chart-name-sig)))
               (text (font-size 11.0 weight 600 wrap none color ,ZUNE-MAGENTA)
                     "CLICK ANY TRACK TO STREAM"))
             (box (flex 1 direction column gap 2 clip #t)
               ,(ui-for
                  (make-computed
                    (lambda ()
                      (let loop ((xs (signal-get tracks-sig)) (i 0) (acc '()))
                        (if (or (null? xs) (>= i 9))
                            (reverse acc)
                            (loop (cdr xs) (+ i 1) (cons (cons i (car xs)) acc))))))
                  (lambda (p) (ncm-track-id (cdr p)))
                  (lambda (pair-sig)
                    (let* ((p (untrack (lambda () (signal-get pair-sig))))
                           (idx (car p))
                           (tr (cdr p)))
                      (pressable
                        (lambda (_) (play-track-at! idx))
                        (lambda (h _a _f)
                          `(box (direction row align center justify space-between height 38 padding (0 12)
                                 while-hover ((translate-x 4.0))
                                 while-tap ((scale 0.99))
                                 transition (,zune-spring-snappy)
                                 bg ,(lambda ()
                                       (cond
                                         ((= (signal-get current-idx-sig) idx) (zcol dark-sig 'surface-hi))
                                         ((signal-get h) (zcol dark-sig 'hover))
                                         (else 0))))
                             (box (direction row align center gap 12)
                               (box (width 3 height 20
                                     bg ,(lambda ()
                                           (if (= (signal-get current-idx-sig) idx) ZUNE-MAGENTA 0))))
                               (text (font-size 12.0 weight 700 wrap none
                                      color ,(lambda ()
                                               (if (= (signal-get current-idx-sig) idx)
                                                   ZUNE-MAGENTA
                                                   (zcol dark-sig 'muted))))
                                     ,(if (< (+ idx 1) 10)
                                          (string-append "0" (number->string (+ idx 1)))
                                          (number->string (+ idx 1))))
                               (box (direction column gap 1)
                                 (text (font-size 13.0 weight 600 wrap none
                                        color ,(lambda () (zcol dark-sig 'text)))
                                       ,(ncm-track-title tr))
                                 (text (font-size 11.0 wrap none
                                        color ,(lambda () (zcol dark-sig 'muted)))
                                       ,(string-append (ncm-track-artist tr) " — " (ncm-track-album tr)))))
                             (text (font-size 12.0 wrap none
                                    color ,(lambda () (zcol dark-sig 'muted)))
                                   ,(ncm-format-ms (ncm-track-duration-ms tr)))))))))))))))

    ;; ---- View 2: collection (Classic Zune 3-Column Browser) -----------
    (define (build-collection-view)
      (define unique-artists
        (make-computed
          (lambda ()
            (let loop ((xs (signal-get tracks-sig)) (acc '("ALL ARTISTS")))
              (if (null? xs)
                  (reverse acc)
                  (let ((a (ncm-track-artist (car xs))))
                    (loop (cdr xs) (if (member a acc) acc (cons a acc)))))))))
      (define filtered-tracks
        (make-computed
          (lambda ()
            (let ((sel (signal-get selected-artist)))
              (let loop ((xs (signal-get tracks-sig)) (i 0) (acc '()))
                (if (null? xs)
                    (reverse acc)
                    (let ((tr (car xs)))
                      (if (or (string=? sel "ALL ARTISTS")
                              (string=? sel (ncm-track-artist tr)))
                          (loop (cdr xs) (+ i 1) (cons (cons i tr) acc))
                          (loop (cdr xs) (+ i 1) acc)))))))))
      (let ((dir (untrack (lambda () (signal-get pivot-dir-sig)))))
      `(box (flex 1 direction row gap 24 padding (12 32 16 32) clip #t
             ,@(zune-enter (* 48.0 dir) 0.0 1.0 zune-metro-decel))
         ;; Column 1: ARTISTS (scrollable)
         (box (width 190 direction column gap 8 clip #t)
           (text (font-size 11.0 weight 700 wrap none color ,(lambda () (zcol dark-sig 'muted)))
                 "ARTISTS")
           (box (flex 1 direction column gap 2 scroll #t clip #t)
             ,(ui-for unique-artists
                (lambda (a) a)
                (lambda (a-sig)
                  (let ((a (untrack (lambda () (signal-get a-sig)))))
                    (pressable
                      (lambda (_) (signal-set! selected-artist a))
                      (lambda (h _a _f)
                        `(box (height 30 padding (0 8) justify center
                               bg ,(lambda () (if (signal-get h) (zcol dark-sig 'hover) 0)))
                           (text (font-size 13.0
                                  weight ,(lambda () (if (string=? (signal-get selected-artist) a) 700 400))
                                  wrap none
                                  color ,(lambda ()
                                           (if (string=? (signal-get selected-artist) a)
                                               ZUNE-MAGENTA
                                               (zcol dark-sig 'text))))
                                 ,a)))))))))
         ;; Column 2: ALBUMS (2x3 Zune Metro Square Tile Grid)
         (box (width 244 direction column gap 10 clip #t)
           (text (font-size 11.0 weight 700 wrap none color ,(lambda () (zcol dark-sig 'muted)))
                 "ALBUMS")
           (box (flex 1 direction column gap 10 clip #t)
             ,(ui-for
                (make-computed
                  (lambda ()
                    (let ((xs (let take6 ((l (signal-get filtered-tracks)) (k 0) (acc '()))
                                (if (or (null? l) (>= k 6)) (reverse acc)
                                    (take6 (cdr l) (+ k 1) (cons (car l) acc))))))
                      (let pair-up ((l xs) (rows '()))
                        (cond
                          ((null? l) (reverse rows))
                          ((null? (cdr l)) (reverse (cons (list (car l)) rows)))
                          (else (pair-up (cddr l) (cons (list (car l) (cadr l)) rows))))))))
                (lambda (row) (ncm-track-id (cdr (car row))))
                (lambda (row-sig)
                  (let ((row (untrack (lambda () (signal-get row-sig)))))
                    `(box (direction row gap 10)
                       ,@(map (lambda (p)
                                (let ((idx (car p)) (tr (cdr p)))
                                  (pressable
                                    (lambda (_) (play-track-at! idx))
                                    (lambda (h _a _f)
                                      `(box (width 116 height 116 padding 10 direction column justify end
                                             bg ,(zune-accent-for-idx idx)
                                             ,@(zune-enter 0.0 10.0 0.94 zune-spring-snappy)
                                             while-hover ((scale 1.04) (translate-y -3.0))
                                             while-tap ((scale 0.95)))
                                         (text (font-size 12.0 weight 700 wrap none color #xFFFFFFFF)
                                               ,(ncm-track-album tr))
                                         (text (font-size 10.0 wrap none color #xFFFFFFCC)
                                               ,(ncm-track-artist tr)))))))
                              row)))))))
         ;; Column 3: SONGS (scrollable)
         (box (flex 1 direction column gap 8 clip #t)
           (text (font-size 11.0 weight 700 wrap none color ,(lambda () (zcol dark-sig 'muted)))
                 ,(lambda () (string-append "SONGS · " (signal-get chart-name-sig))))
           (box (flex 1 direction column gap 2 scroll #t clip #t)
             ,(ui-for filtered-tracks
                (lambda (p) (ncm-track-id (cdr p)))
                (lambda (pair-sig)
                  (let* ((p (untrack (lambda () (signal-get pair-sig))))
                         (idx (car p))
                         (tr (cdr p)))
                    (pressable
                      (lambda (_) (play-track-at! idx))
                      (lambda (h _a _f)
                        `(box (direction row align center justify space-between height 34 padding (0 10) gap 12
                               while-hover ((translate-x 4.0))
                               while-tap ((scale 0.99))
                               transition (,zune-spring-snappy)
                               bg ,(lambda ()
                                     (cond
                                       ((= (signal-get current-idx-sig) idx) (zcol dark-sig 'surface-hi))
                                       ((signal-get h) (zcol dark-sig 'hover))
                                       (else 0))))
                           (box (flex 1 direction row align center gap 10 clip #t)
                             (text (font-size 13.0
                                    weight ,(lambda () (if (= (signal-get current-idx-sig) idx) 700 400))
                                    wrap none
                                    color ,(lambda ()
                                             (if (= (signal-get current-idx-sig) idx)
                                                 ZUNE-MAGENTA
                                                 (zcol dark-sig 'text))))
                                   ,(ncm-track-title tr))
                             (text (font-size 11.0 wrap none color ,(lambda () (zcol dark-sig 'muted)))
                                   ,(string-append "— " (ncm-track-artist tr))))
                           (text (font-size 11.0 wrap none color ,(lambda () (zcol dark-sig 'muted)))
                                 ,(ncm-format-ms (ncm-track-duration-ms tr))))))))))))))

    ;; ---- View 3: now playing (Kinetic Stage + Spectrum + Synced LRC) --
    (define (build-now-playing-view)
      (let ((dir (untrack (lambda () (signal-get pivot-dir-sig)))))
      `(box (flex 1 direction row gap 40 padding (24 44 24 44) align center clip #t
             ,@(zune-enter (* 48.0 dir) 0.0 1.0 zune-metro-decel))
         ;; Left: Album Art + Live 16-Band FFmpeg PCM Spectrum Visualizer
         (box (width 300 direction column gap 18
               ,@(zune-enter 0.0 16.0 0.94 zune-spring-smooth))
           (box (width 300 height 300
                 shadow-color #x00000066 shadow-blur 24.0 shadow-oy 10.0
                 while-hover ((scale 1.02))
                 transition (,zune-spring-smooth))
             ,(zune-cover-tile 300 (lambda () (untrack current-track))))
           (box (direction column gap 6)
             (text (font-size 10.0 weight 700 wrap none color ,(lambda () (zcol dark-sig 'muted)))
                   "LIVE SPECTRUM · LIBAVCODEC PCM")
             ,(canvas 300 60
                (lambda (p w h)
                  (let ((spec (signal-get spectrum-sig))
                        (bar-w (/ (- w 30.0) 16.0)))
                    (let loop ((i 0))
                      (if (< i 16)
                          (let* ((v (max 0.08 (min 1.0 (vector-ref spec i))))
                                 (bh (* v h))
                                 (bx (* i (+ bar-w 2.0)))
                                 (by (- h bh))
                                 (col (if (< i 8) ZUNE-ORANGE ZUNE-MAGENTA)))
                            (painter-quad! p bx by bar-w bh col 0.0)
                            (loop (+ i 1))))))))))

         ;; Right: Giant Zune Typography + Live Synced Lyrics
         (box (flex 1 direction column gap 16 clip #t)
           (box (direction column gap 6)
             (text (font-size 11.0 weight 700 wrap none color ,ZUNE-ORANGE)
                   "NOW PLAYING · MUSIC.163.COM")
             (text (font-size 42.0 weight 300 wrap none
                    color ,(lambda () (zcol dark-sig 'text)))
                   ,(lambda () (ncm-track-title (current-track))))
             (text (font-size 16.0 weight 500 wrap none
                    color ,(lambda () (zcol dark-sig 'muted)))
                   ,(lambda () (string-append (ncm-track-artist (current-track))
                                              "  ·  "
                                              (ncm-track-album (current-track))))))
           ;; Orangenta Divider Bar
           (box (width 160 height 3 bg ,ZUNE-ORANGE bg2 ,ZUNE-MAGENTA grad-dir 1))
           ;; Synced LRC Lyrics (reactive highlight follows pos-sec-sig)
           (box (direction column gap 10 padding (10 0))
             (text (font-size 10.0 weight 700 wrap none color ,(lambda () (zcol dark-sig 'muted)))
                   "LYRICS")
             ,(ui-for
                (make-computed
                  (lambda ()
                    (let* ((lrc (signal-get lyrics-sig))
                           (active (ncm-lyric-at-time lrc (signal-get pos-sec-sig)))
                           (start (max 0 (- active 2))))
                      (let loop ((xs lrc) (i 0) (acc '()))
                        (if (or (null? xs) (>= i (+ start 7)))
                            (reverse acc)
                            (if (>= i start)
                                (loop (cdr xs) (+ i 1)
                                      (cons (list i (= i active) (cdar xs)) acc))
                                (loop (cdr xs) (+ i 1) acc)))))))
                (lambda (row) (car row))
                (lambda (row-sig)
                  `(box (,@(zune-enter 0.0 10.0 1.0 zune-metro-decel))
                     (text (font-size ,(lambda () (if (cadr (signal-get row-sig)) 21.0 15.0))
                            weight ,(lambda () (if (cadr (signal-get row-sig)) 700 400))
                            wrap none
                            color ,(lambda ()
                                     (if (cadr (signal-get row-sig))
                                         ZUNE-MAGENTA
                                         (zcol dark-sig 'muted))))
                           ,(lambda () (list-ref (signal-get row-sig) 2)))))))))))

    ;; ---- Persistent Zune Bottom Transport Bar -------------------------
    (define (build-transport-bar)
      `(box (height 78 direction column
             bg ,(lambda () (zcol dark-sig 'bar-bg))
             border-width 1.0 border-color ,(lambda () (zcol dark-sig 'border)))
         ;; Full-width Orangenta Interactive Scrub Bar
         ,(pressable
            (lambda (ev)
              (let* ((mx (cadr ev))
                     (ws (untrack (lambda () (signal-get window-size-signal))))
                     (win-w (let ((w (vector-ref ws 0))) (if (> w 0.0) w 1120.0)))
                     (ratio (max 0.0 (min 1.0 (/ mx win-w))))
                     (dur (untrack (lambda () (signal-get dur-sec-sig))))
                     (target (* ratio dur)))
                (signal-set! pos-sec-sig target)
                (if (> audio-handle 0) (ui-audio-seek audio-handle target))))
            (lambda (_h _a _f)
              `(box (height 4 bg ,(lambda () (zcol dark-sig 'surface-hi)))
                 (box (height 4
                       width ,(lambda ()
                                (let* ((ws (signal-get window-size-signal))
                                       (win-w (let ((w (vector-ref ws 0))) (if (> w 0.0) w 1120.0)))
                                       (dur (max 1.0 (signal-get dur-sec-sig)))
                                       (pos (signal-get pos-sec-sig)))
                                  (* win-w (max 0.0 (min 1.0 (/ pos dur))))))
                       bg ,ZUNE-ORANGE bg2 ,ZUNE-MAGENTA grad-dir 1)))))

         ;; Main Transport Row
         (box (flex 1 direction row align center justify space-between padding (0 28))
           ;; Track Info + Heart
           (box (width 300 direction row align center gap 12)
             (box (width 42 height 42 align center justify center
                   bg ,ZUNE-ORANGE bg2 ,ZUNE-MAGENTA grad-dir 1)
               ,(zune-mini-eq))
             (box (flex 1 direction column gap 2 clip #t)
               (text (font-size 14.0 weight 600 wrap none
                      color ,(lambda () (zcol dark-sig 'text)))
                     ,(lambda () (ncm-track-title (current-track))))
               (text (font-size 11.0 wrap none
                      color ,(lambda () (zcol dark-sig 'muted)))
                     ,(lambda () (ncm-track-artist (current-track)))))
             ,(pressable
                (lambda (_)
                  (let* ((tid (ncm-track-id (untrack current-track)))
                         (cur (untrack (lambda () (signal-get liked-ids-sig)))))
                    (if (memv tid cur)
                        (signal-set! liked-ids-sig
                          (let loop ((xs cur) (acc '()))
                            (cond ((null? xs) (reverse acc))
                                  ((= (car xs) tid) (loop (cdr xs) acc))
                                  (else (loop (cdr xs) (cons (car xs) acc))))))
                        (signal-set! liked-ids-sig (cons tid cur)))))
                (lambda (h _a _f)
                  `(box (width 28 height 28 align center justify center
                         while-hover ((scale 1.15))
                         while-tap ((scale 0.85))
                         transition (,zune-spring-snappy))
                     (text (font-size 16.0 weight 700 wrap none
                            color ,(lambda ()
                                     (if (memv (ncm-track-id (current-track)) (signal-get liked-ids-sig))
                                         ZUNE-MAGENTA
                                         (zcol dark-sig 'muted))))
                           ,(lambda ()
                              (if (memv (ncm-track-id (current-track)) (signal-get liked-ids-sig))
                                  "♥" "♡")))))))

           ;; Center Playback Controls (Zune Iconic Circle Play/Pause)
           (box (direction row align center gap 18)
             ,(pressable (lambda (_) (signal-update! shuffle-sig not))
                (lambda (_h _a _f)
                  `(text (font-size 11.0 weight 700 wrap none
                          color ,(lambda () (if (signal-get shuffle-sig) ZUNE-MAGENTA (zcol dark-sig 'muted))))
                         "SHUF")))
             ,(pressable (lambda (_) (prev-track!))
                (lambda (h _a _f)
                  `(box (width 32 height 32 radius 16.0 align center justify center
                         bg ,(lambda () (if (signal-get h) (zcol dark-sig 'hover) 0))
                         while-tap ((scale 0.92)))
                     ,(ui-icon 0 16 (lambda () (zcol dark-sig 'text))))))
             ,(pressable (lambda (_) (toggle-play!))
                (lambda (h _a _f)
                  `(box (width 44 height 44 radius 22.0 align center justify center
                         bg ,(lambda () (if (signal-get h) ZUNE-MAGENTA 0))
                         border-width 2.0
                         border-color ,(lambda () (if (signal-get playing-sig) ZUNE-MAGENTA (zcol dark-sig 'text)))
                         while-hover ((scale 1.07))
                         while-tap ((scale 0.90))
                         transition (,zune-spring-snappy))
                     ,(canvas 18 18
                        (lambda (p _w _h)
                          (let ((col (if (signal-get h) #xFFFFFFFF (zcol dark-sig 'text))))
                            (if (signal-get playing-sig)
                                (begin
                                  (painter-quad! p 3.0 2.0 4.0 14.0 col 0.0)
                                  (painter-quad! p 11.0 2.0 4.0 14.0 col 0.0))
                                (let ((pb (make-path)))
                                  (path-move-to! pb 4.0 2.0)
                                  (path-line-to! pb 16.0 9.0)
                                  (path-line-to! pb 4.0 16.0)
                                  (path-close! pb)
                                  (painter-path! p pb col 0.0 #t)))))))))
             ,(pressable (lambda (_) (next-track!))
                (lambda (h _a _f)
                  `(box (width 32 height 32 radius 16.0 align center justify center
                         bg ,(lambda () (if (signal-get h) (zcol dark-sig 'hover) 0))
                         while-tap ((scale 0.92)))
                     ,(ui-icon 1 16 (lambda () (zcol dark-sig 'text))))))
             ,(pressable
                (lambda (_)
                  (let ((r (untrack (lambda () (signal-get repeat-sig)))))
                    (signal-set! repeat-sig
                      (cond ((eq? r 'off) 'all) ((eq? r 'all) 'one) (else 'off)))))
                (lambda (_h _a _f)
                  `(text (font-size 11.0 weight 700 wrap none
                          color ,(lambda () (if (eq? (signal-get repeat-sig) 'off)
                                                (zcol dark-sig 'muted)
                                                ZUNE-ORANGE)))
                         ,(lambda ()
                            (let ((r (signal-get repeat-sig)))
                              (cond ((eq? r 'one) "REP 1")
                                    ((eq? r 'all) "REP")
                                    (else "REP"))))))))

           ;; Right: Timecode + Volume
           (box (width 240 direction row align center justify end gap 14)
             (text (font-size 12.0 weight 500 wrap none
                    color ,(lambda () (zcol dark-sig 'muted)))
                   ,(lambda ()
                      (string-append (format-sec (signal-get pos-sec-sig))
                                     " / "
                                     (format-sec (signal-get dur-sec-sig)))))
             ,(pressable
                (lambda (_)
                  (let ((v (untrack (lambda () (signal-get vol-sig)))))
                    (let ((nv (if (> v 0.05) 0.0 0.85)))
                      (signal-set! vol-sig nv)
                      (if (> audio-handle 0) (ui-audio-set-volume audio-handle nv)))))
                (lambda (_h _a _f)
                  `(box (direction row align center gap 4)
                     (text (font-size 10.0 weight 700 wrap none
                            color ,(lambda () (zcol dark-sig 'muted)))
                           "VOL")
                     (box (width 64 height 4 bg ,(lambda () (zcol dark-sig 'surface-hi)))
                       (box (height 4
                             width ,(lambda () (* 64.0 (signal-get vol-sig)))
                             bg ,ZUNE-ORANGE bg2 ,ZUNE-MAGENTA grad-dir 1))))))))))

    ;; ---- Root Zune Shell ----------------------------------------------
    ;; Poll FFmpeg playback position + 16-band spectrum at ~30Hz while active
    (if live-fetch?
        (begin
          (load-chart! ncm-chart-hot "热歌榜 · HOT 50")
          (ui-spawn-async
            (lambda ()
              (let loop ()
                (virtual-thread-sleep! 0.05)
                (ui-enqueue-main!
                  (lambda ()
                    (if (and (> audio-handle 0)
                             (= (ui-audio-status audio-handle status-bv) 0))
                        (let ((pl (= (bv-ref-i32-le status-bv 0) 1))
                              (ended (= (bv-ref-i32-le status-bv 4) 1))
                              (pos (bv-ref-f32-le status-bv 8))
                              (dur (bv-ref-f32-le status-bv 12))
                              (spec (make-vector 16 0.0)))
                          (signal-set! playing-sig pl)
                          (signal-set! pos-sec-sig pos)
                          (if (> dur 1.0) (signal-set! dur-sec-sig dur))
                          (let sloop ((i 0))
                            (if (< i 16)
                                (begin
                                  (vector-set! spec i (bv-ref-f32-le status-bv (+ 20 (* i 4))))
                                  (sloop (+ i 1)))))
                          (signal-set! spectrum-sig spec)
                          (if ended
                              (let ((rep (untrack (lambda () (signal-get repeat-sig)))))
                                (cond
                                  ((eq? rep 'one) (play-track-at! (untrack (lambda () (signal-get current-idx-sig)))))
                                  ((eq? rep 'all) (next-track!)))))))))
                (loop)))
            #f)))

    `(box (width ,(lambda () (vector-ref (signal-get window-size-signal) 0))
           height ,(lambda () (vector-ref (signal-get window-size-signal) 1))
           direction column bg ,(lambda () (zcol dark-sig 'bg)))
       ;; Top Zune Header: Wordmark + Lowercase Panorama Pivot + Theme Toggle
       (box (height 72 direction row align center justify space-between padding (14 32 8 32) clip #t)
         (box (direction row align center gap 28)
           ;; Zune Gem Accent + Wordmark
           (box (direction row align center gap 8)
             (box (width 10 height 28 bg ,ZUNE-ORANGE bg2 ,ZUNE-MAGENTA grad-dir 0))
             (text (font-size 20.0 weight 700 wrap none
                    color ,(lambda () (zcol dark-sig 'text)))
                   "zune"))
           ;; Pivot Navigation
           (box (direction row align center gap 22)
             ,(zune-pivot-item 'quickplay "quickplay")
             ,(zune-pivot-item 'collection "collection")
             ,(zune-pivot-item 'nowplaying "now playing")))
         ;; Right: Light/Dark Canvas Switch
         ,(pressable (lambda (_) (signal-update! dark-sig not))
            (lambda (h _a _f)
              `(box (height 28 padding (0 12) align center justify center
                     bg ,(lambda () (if (signal-get h) (zcol dark-sig 'hover) (zcol dark-sig 'surface)))
                     border-width 1.0 border-color ,(lambda () (zcol dark-sig 'border))
                     while-hover ((scale 1.03))
                     while-tap ((scale 0.96))
                     transition (,zune-spring-snappy))
                 (text (font-size 11.0 weight 700 wrap none
                        color ,(lambda () (zcol dark-sig 'text)))
                       ,(lambda () (if (signal-get dark-sig) "LIGHT CANVAS" "DARK CANVAS")))))))

       ;; Active Pivot Body (exact height = window - header(72) - transport(78))
       (box (height ,(lambda ()
                       (max 240.0 (- (vector-ref (signal-get window-size-signal) 1) 150.0)))
             direction column clip #t)
         ,(ui-show (make-computed (lambda () (eq? (signal-get view-sig) 'quickplay)))
            build-quickplay-view)
         ,(ui-show (make-computed (lambda () (eq? (signal-get view-sig) 'collection)))
            build-collection-view)
         ,(ui-show (make-computed (lambda () (eq? (signal-get view-sig) 'nowplaying)))
            build-now-playing-view))

       ;; Persistent Bottom Zune Transport Bar
       ,(build-transport-bar))))

;; ---- CLI Entry Point --------------------------------------------------
(define (parse-cli-args args)
  (let loop ((xs args) (png #f) (view 'quickplay) (dark? #t))
    (cond
      ((null? xs) (values png view dark?))
      ((and (string=? (car xs) "--headless-png") (pair? (cdr xs)))
       (loop (cddr xs) (cadr xs) view dark?))
      ((and (string=? (car xs) "--view") (pair? (cdr xs)))
       (let ((v (cadr xs)))
         (loop (cddr xs) png
               (cond ((string=? v "collection") 'collection)
                     ((string=? v "nowplaying") 'nowplaying)
                     (else 'quickplay))
               dark?)))
      ((and (string=? (car xs) "--theme") (pair? (cdr xs)))
       (loop (cddr xs) png view (not (string=? (cadr xs) "light"))))
      (else (loop (cdr xs) png view dark?)))))

(let-values (((png-path view dark?) (parse-cli-args (cdr (command-line)))))
  (if png-path
      (let* ((w 1180)
             (h 720)
             (rgba (ui-run-headless-frame w h
                     (lambda ()
                       (signal-set! window-size-signal (vector (inexact w) (inexact h)))
                       (build-zune-player view dark? #f)))))
        (write-headless-png png-path w h rgba)
        (display "Wrote Zune player headless PNG to ")
        (display png-path) (newline))
      (ui-run "Zune · NetEase Cloud Music" 1180 720
              (lambda () (build-zune-player view dark? #t)))))
