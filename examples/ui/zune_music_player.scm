;; Nune — Metro-Inspired Network Music Player
;; Powered by NPL UI (wgpu-native 120Hz) + FFmpeg (libavcodec / libavformat).
;;
;; Interactive run:
;;   NPL_NATIVE_LINK=shared npl --locked run zune-music-player
;; Headless PNG preview:
;;   NPL_NATIVE_LINK=shared npl --locked run zune-music-player --headless-png nune.png --view nowplaying --theme dark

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

;; ---- Nune Design Tokens (Orangenta + Metro Typography) ----------------
(define NUNE-ORANGE  #xF36F21FF)
(define NUNE-MAGENTA #xED008CFF)
(define NUNE-PINK    #xE6007EFF)

(define (nune-palette dark?)
  (if dark?
      (list (cons 'bg         #x0E0E11FF)
            (cons 'surface    #x17171CFF)
            (cons 'surface-hi #x222229FF)
            (cons 'hover      #x2A2A34FF)
            (cons 'border     #x2B2B35FF)
            (cons 'text       #xF4F4F6FF)
            (cons 'muted      #x8B8B99FF)
            (cons 'subtle     #x4B4B58FF)
            (cons 'bar-bg     #x121216FF))
      (list (cons 'bg         #xFFFFFFFF)
            (cons 'surface    #xF4F4F6FF)
            (cons 'surface-hi #xEAEAEFFF)
            (cons 'hover      #xE2E2E8FF)
            (cons 'border     #xDCDCE2FF)
            (cons 'text       #x141418FF)
            (cons 'muted      #x767684FF)
            (cons 'subtle     #xB6B6C2FF)
            (cons 'bar-bg     #xF8F8FAFF))))

(define (ncol dark-sig key)
  (let ((p (assq key (nune-palette (signal-get dark-sig)))))
    (if p (cdr p) #xFFFFFFFF)))

(define (nune-accent-for-idx idx)
  (let ((pal (vector #xED008CFF #xF36F21FF #x8C2D9CFF #x00A4EFFF
                     #xD83B01FF #xB4009EFF #x107C10FF #x008272FF)))
    (vector-ref pal (modulo (abs idx) (vector-length pal)))))

(define (format-sec sec)
  (ncm-format-ms (* (max 0.0 sec) 1000.0)))

(define (format-track-num idx)
  (let ((n (+ idx 1)))
    (if (< n 10)
        (string-append "0" (number->string n))
        (number->string n))))

(define (string-hash-idx s)
  (let ((n (string-length s)))
    (let loop ((i 0) (acc 0))
      (if (>= i n)
          acc
          (loop (+ i 1) (+ (* acc 31) (char->integer (string-ref s i))))))))

;; Extract deduplicated list of albums from tracks:
;; each entry is (list album-id album-name artist-id artist-name cover-url track-count)
(define (extract-albums tracks)
  (let loop ((xs tracks) (seen '()) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let* ((tr (car xs))
               (al-name (ncm-track-album tr))
               (ar-name (ncm-track-artist tr))
               (key (string-append al-name "::" ar-name)))
          (if (member key seen)
              (loop (cdr xs) seen acc)
              (let ((cnt (let count-loop ((ys tracks) (c 0))
                           (if (null? ys) c
                               (count-loop (cdr ys)
                                           (if (and (string=? (ncm-track-album (car ys)) al-name)
                                                    (string=? (ncm-track-artist (car ys)) ar-name))
                                               (+ c 1) c))))))
                (loop (cdr xs)
                      (cons key seen)
                      (cons (list (ncm-track-album-id tr)
                                  al-name
                                  (ncm-track-artist-id tr)
                                  ar-name
                                  (ncm-track-cover-url tr)
                                  cnt)
                            acc))))))))

;; Extract deduplicated list of artists from tracks:
;; each entry is (list artist-id artist-name first-album track-count)
(define (extract-artists tracks)
  (let loop ((xs tracks) (seen '()) (acc '()))
    (if (null? xs)
        (reverse acc)
        (let* ((tr (car xs))
               (ar-name (ncm-track-artist tr)))
          (if (member ar-name seen)
              (loop (cdr xs) seen acc)
              (let ((cnt (let count-loop ((ys tracks) (c 0))
                           (if (null? ys) c
                               (count-loop (cdr ys)
                                           (if (string=? (ncm-track-artist (car ys)) ar-name)
                                               (+ c 1) c))))))
                (loop (cdr xs)
                      (cons ar-name seen)
                      (cons (list (ncm-track-artist-id tr)
                                  ar-name
                                  (ncm-track-album tr)
                                  cnt
                                  (ncm-track-cover-url tr))
                            acc))))))))

;; Group a flat list into rows of at most `cols` elements
(define (chunk-rows lst cols)
  (let loop ((xs lst) (cur '()) (k 0) (acc '()))
    (cond
      ((null? xs)
       (reverse (if (null? cur) acc (cons (reverse cur) acc))))
      ((= k cols)
       (loop xs '() 0 (cons (reverse cur) acc)))
      (else
       (loop (cdr xs) (cons (car xs) cur) (+ k 1) acc)))))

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

;; ---- Nune Music Player Application ------------------------------------
(define (build-nune-player initial-view initial-dark? live-fetch?)
  (let* ((init-tracks      (ncm-demo-tracks))
         (dark-sig         (make-signal initial-dark?))
         ;; Views: 'quickplay | 'collection | 'artist | 'album | 'nowplaying
         (view-sig         (make-signal initial-view))
         (prev-view-sig    (make-signal 'collection))
         ;; Collection sub-views: 'overview | 'artists | 'albums | 'songs | 'favorites
         (col-tab-sig      (make-signal 'overview))
         ;; Main browsable library (chart / search)
         (tracks-sig       (make-signal init-tracks))
         (chart-name-sig   (make-signal "热歌榜 · HOT 50"))
         (selected-artist  (make-signal "ALL ARTISTS"))
         ;; Active playback queue (independent from browsing!)
         (queue-sig        (make-signal init-tracks))
         (current-idx-sig  (make-signal 0))
         (current-track-sig (make-signal (car init-tracks)))
         ;; Artist detail view state
         (active-artist-sig (make-signal (list 0 "周杰伦")))
         (artist-tracks-sig (make-signal init-tracks))
         (artist-loading-sig (make-signal #f))
         ;; Album detail view state: (list album-id album-name artist-id artist-name cover-url)
         (active-album-sig  (make-signal (list 0 "叶惠美" 0 "周杰伦" "")))
         (album-tracks-sig  (make-signal init-tracks))
         (album-loading-sig (make-signal #f))
         ;; Playback & audio state
         (playing-sig      (make-signal #f))
         (pos-sec-sig      (make-signal 48.0))
         (pos-sec-int-sig  (make-signal 48))
         (dur-sec-sig      (make-signal 269.0))
         (vol-sig          (make-signal 0.85))
         (shuffle-sig      (make-signal #f))
         (repeat-sig       (make-signal 'all))            ; 'off | 'all | 'one
         (liked-ids-sig    (make-signal '(186016 65766)))
         (status-sig       (make-signal (if (ui-media-available?)
                                            "Audio Ready · Nune"
                                            "Preview Mode (Audio engine unavailable)")))
         (lyrics-sig       (make-signal
                             '((0.0  . "故事的小黄花 从出生那年就飘着")
                               (18.0 . "童年的荡秋千 随记忆一直晃到现在")
                               (34.0 . "Re So So Si Do Si La So La Si Si Si Si La Si La So")
                               (47.0 . "吹着前奏望着天空 我想起花瓣试着掉落")
                               (62.0 . "为你翘课的那一天 花落的那一天")
                               (76.0 . "教室的那一间 我怎么看不见")
                               (90.0 . "消失的下雨天 我好想再淋一遍"))))
         (spectrum-sig     (make-signal (vector 0.25 0.45 0.72 0.85 0.62 0.78 0.90 0.55
                                                0.68 0.82 0.60 0.48 0.74 0.52 0.35 0.22)))
         (search-buf       (make-text-buffer "" #f))
         (audio-handle     -1)
         (play-seq         0)    ; monotonic generation counter -> prevents overlapping tracks
         (artist-seq       0)
         (album-seq        0)
         (status-bv        (make-bytevector 92 0))
         (pivot-dir-sig    (make-signal 1.0)))

    ;; Shared reactive cover-art cache (url -> signal of decoded GPU image ID)
    ;; Unified 260px resolution shared across grids, album detail, and now playing
    ;; so switching views reuses the already-decoded GPU texture with zero reload.
    ;; Bounded to 128 entries with LRU eviction via ui-image-destroy.
    (define cover-cache '())
    (define cover-cache-max 128)
    (define empty-cover-sig (make-signal -1))

    (define (cover-cache-touch! url)
      (let loop ((xs cover-cache) (prev '()))
        (cond
          ((null? xs) #f)
          ((string=? (caar xs) url)
           (let ((entry (car xs)))
             (set! cover-cache (cons entry (append (reverse prev) (cdr xs))))
             entry))
          (else (loop (cdr xs) (cons (car xs) prev))))))

    (define (cover-cache-evict-if-needed!)
      (if (> (length cover-cache) cover-cache-max)
          (let* ((keep-u1 (ncm-track-cover-url (untrack (lambda () (signal-get current-track-sig)))))
                 (keep-u2 (list-ref (untrack (lambda () (signal-get active-album-sig))) 4))
                 (rev (reverse cover-cache)))
            (let loop ((xs rev) (kept '()) (evicted? #f))
              (cond
                ((null? xs)
                 (set! cover-cache kept))
                ((and (not evicted?)
                      (not (string=? (caar xs) keep-u1))
                      (not (string=? (caar xs) keep-u2)))
                 (let ((cid (untrack (lambda () (signal-get (cdar xs))))))
                   (if (> cid 0) (ui-image-destroy cid)))
                 (loop (cdr xs) kept #t))
                (else
                 (loop (cdr xs) (cons (car xs) kept) evicted?)))))))

    (define (get-cover-sig url)
      (if (or (not (string? url)) (= (string-length url) 0))
          empty-cover-sig
          (let ((hit (cover-cache-touch! url)))
            (if hit
                (cdr hit)
                (let ((sig (make-signal -1)))
                  (set! cover-cache (cons (cons url sig) cover-cache))
                  (cover-cache-evict-if-needed!)
                  (if (and live-fetch? (ui-media-available?))
                      (ui-spawn-async
                        (lambda ()
                          (let ((cid (ncm-fetch-cover-image url 260)))
                            (if (> cid 0)
                                (ui-enqueue-main!
                                  (lambda ()
                                    (if (assoc url cover-cache)
                                        (signal-set! sig cid)
                                        (ui-image-destroy cid)))))))
                        #f))
                  sig)))))

    (define cover-id-sig
      (make-computed
        (lambda ()
          (signal-get (get-cover-sig (ncm-track-cover-url (signal-get current-track-sig)))))))

    (define album-cover-sig
      (make-computed
        (lambda ()
          (signal-get (get-cover-sig (list-ref (signal-get active-album-sig) 4))))))

    (define (pivot-rank sym)
      (cond ((eq? sym 'quickplay) 0)
            ((eq? sym 'collection) 1)
            ((eq? sym 'artist) 2)
            ((eq? sym 'album) 3)
            (else 4)))

    (define (switch-view! next-sym)
      (let ((cur (untrack (lambda () (signal-get view-sig)))))
        (if (not (eq? cur next-sym))
            (begin
              (if (memq cur '(quickplay collection nowplaying))
                  (signal-set! prev-view-sig cur))
              (signal-set! pivot-dir-sig
                (if (>= (pivot-rank next-sym) (pivot-rank cur)) 1.0 -1.0))
              (signal-set! view-sig next-sym)))))

    ;; 120Hz Metro deceleration curve & tactile springs (skipped in headless 1-frame PNG)
    (define nune-metro-decel '(transform tween 0.26 0.10 0.90 0.20 1.00))
    (define nune-spring-snappy '(transform spring 460.0 30.0))
    (define nune-spring-smooth '(transform spring 300.0 25.0))

    (define (nune-enter dx dy sc tr)
      (if live-fetch?
          `(initial ((translate-x ,dx) (translate-y ,dy) (scale ,sc) (opacity 0.0))
            animate ((translate-x 0.0) (translate-y 0.0) (scale 1.0) (opacity 1.0))
            transition (,tr))
          '()))

    ;; Live 3-bar mini equalizer driven by FFmpeg PCM spectrum
    (define (nune-mini-eq)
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

    ;; Viewport height available between Header(72) and Transport(78)
    (define (body-h)
      (max 240.0 (- (vector-ref (signal-get window-size-signal) 1) 150.0)))

    ;; Clipped, mouse-wheel-scrollable vertical container with auto-computed max-scroll
    ;; and visible scrollbar. Explicit height prevents overflowing over sibling headers;
    ;; inner flex-shrink 0 prevents row squashing when content exceeds one screen.
    (define (nune-scroll-box height-fn gap-px . children)
      (let* ((scroll-y-sig (make-signal 0.0))
             (inner (mount-vnode `(box (direction column flex-shrink 0 gap ,gap-px padding (0 10 14 0))
                                     ,@children)))
             (node (mount-vnode `(scroll-view (height ,height-fn flex-shrink 0 direction column clip #t)
                                   ,inner))))
        (define (compute-max-scroll)
          (max 0.0 (- (node-rect-h inner) (node-rect-h node))))
        (create-effect
          (lambda ()
            (let* ((ms (compute-max-scroll))
                   (sy (max 0.0 (min ms (signal-get scroll-y-sig)))))
              (node-scroll-set! node 0.0 sy))))
        (node-prop-set! node 'on-wheel
          (lambda (ev)
            (let* ((dy (cadr ev))
                   (ms (compute-max-scroll))
                   (cur (untrack (lambda () (signal-get scroll-y-sig))))
                   (nxt (max 0.0 (min ms (- cur dy)))))
              (signal-set! scroll-y-sig nxt)
              'stop)))
        (node-prop-set! node 'on-paint
          (lambda (dl x y w h)
            (let ((ms (compute-max-scroll)))
              (if (and (> ms 1.0) (> h 0.0))
                  (let* ((sy (max 0.0 (min ms (untrack (lambda () (signal-get scroll-y-sig))))))
                         (content-h (+ h ms))
                         (thumb-h (max 28.0 (* h (/ h content-h))))
                         (travel (max 0.0 (- h thumb-h)))
                         (ratio (min 1.0 (/ sy ms)))
                         (tx (- (+ x w) 5.0))
                         (dark? (untrack (lambda () (signal-get dark-sig)))))
                    (draw-quad! dl tx y 4.0 h (if dark? #xFFFFFF18 #x00000014) 2.0)
                    (draw-quad! dl tx (+ y (* travel ratio)) 4.0 thumb-h
                                (if dark? #xFFFFFF66 #x00000048) 2.0))))))
        (create-effect
          (lambda ()
            (node-prop-set! node 'scroll-rev (signal-get scroll-y-sig))))
        node))

    (define (current-track)
      (signal-get current-track-sig))

    (define (is-current-track? tr)
      (= (ncm-track-id tr) (ncm-track-id (current-track))))

    ;; Strictly stop and dispose any active audio stream immediately
    (define (stop-audio!)
      (if (> audio-handle 0)
          (let ((h audio-handle))
            (set! audio-handle -1)
            (ui-audio-close h)))
      (signal-set! playing-sig #f))

    ;; Play a specific track from a given queue list (atomic: never overlaps 2 streams)
    (define (play-from-list! track-list idx)
      (let ((n (length track-list)))
        (if (> n 0)
            (let* ((safe-idx (modulo idx n))
                   (tr (list-ref track-list safe-idx))
                   (tid (ncm-track-id tr)))
              ;; Bump generation FIRST so any in-flight async fetch is immediately invalidated
              (set! play-seq (+ play-seq 1))
              (let ((my-seq play-seq))
                (stop-audio!)
                (signal-set! queue-sig track-list)
                (signal-set! current-idx-sig safe-idx)
                (signal-set! current-track-sig tr)
                (signal-set! pos-sec-sig 0.0)
                (signal-set! pos-sec-int-sig 0)
                (signal-set! dur-sec-sig (/ (inexact (max 1000 (ncm-track-duration-ms tr))) 1000.0))
                (signal-set! status-sig (string-append "Loading " (ncm-track-title tr) "..."))
                (ui-spawn-async
                  (lambda ()
                    (let ((url (ncm-song-url tid))
                          (lrc (ncm-lyrics tid)))
                      (ui-enqueue-main!
                        (lambda ()
                          ;; Discard stale result if user already switched to another track!
                          (if (= my-seq play-seq)
                              (begin
                                (if (pair? lrc)
                                    (signal-set! lyrics-sig lrc)
                                    (signal-set! lyrics-sig
                                      (list (cons 0.0 (string-append (ncm-track-title tr) " — 暂无同步歌词")))))
                                (if (ui-media-available?)
                                    (if (and (string? url) (> (string-length url) 8))
                                        (begin
                                          ;; Defensive close right before open: guarantees <=1 active handle
                                          (stop-audio!)
                                          (let ((h (ui-audio-open url)))
                                            (if (> h 0)
                                                (begin
                                                  (set! audio-handle h)
                                                  (ui-audio-set-volume h (untrack (lambda () (signal-get vol-sig))))
                                                  (signal-set! playing-sig #t)
                                                  (signal-set! status-sig
                                                    (string-append "Playing · " (ncm-track-artist tr) " — " (ncm-track-title tr))))
                                                (begin
                                                  (signal-set! playing-sig #f)
                                                  (signal-set! status-sig "Stream open failed (network error)")))))
                                        (begin
                                          (signal-set! playing-sig #f)
                                          (signal-set! status-sig
                                            (string-append "VIP / 版权受限，暂无免费音源 · " (ncm-track-title tr)))))
                                    (signal-set! status-sig "Preview mode (FFmpeg not linked)"))))))))
                  #f))))))

    (define (play-track-at! idx)
      (play-from-list! (untrack (lambda () (signal-get tracks-sig))) idx))

    (define (toggle-play!)
      (if (> audio-handle 0)
          (if (untrack (lambda () (signal-get playing-sig)))
              (begin (ui-audio-pause audio-handle) (signal-set! playing-sig #f))
              (begin (ui-audio-play audio-handle) (signal-set! playing-sig #t)))
          (play-from-list! (untrack (lambda () (signal-get queue-sig)))
                           (untrack (lambda () (signal-get current-idx-sig))))))

    (define (next-track!)
      (let* ((q (untrack (lambda () (signal-get queue-sig))))
             (n (length q))
             (cur (untrack (lambda () (signal-get current-idx-sig))))
             (shuf? (untrack (lambda () (signal-get shuffle-sig)))))
        (if (> n 0)
            (let ((nxt (if (and shuf? (> n 1))
                           (modulo (+ cur 1 (modulo (+ (* cur 7) play-seq 3) (- n 1))) n)
                           (modulo (+ cur 1) n))))
              (play-from-list! q nxt)))))

    (define (prev-track!)
      (let* ((q (untrack (lambda () (signal-get queue-sig))))
             (n (length q))
             (cur (untrack (lambda () (signal-get current-idx-sig)))))
        (if (> n 0)
            (play-from-list! q (modulo (- cur 1) n)))))

    ;; ---- Deep-Link Navigation: Open Artist & Open Album Views ---------
    (define (open-artist! artist-id artist-name)
      (if (and (string? artist-name) (> (string-length artist-name) 0))
          (begin
            (set! artist-seq (+ artist-seq 1))
            (let* ((my-seq artist-seq)
                   (local-matches
                     (let loop ((xs (untrack (lambda () (signal-get tracks-sig)))) (acc '()))
                       (if (null? xs) (reverse acc)
                           (loop (cdr xs)
                                 (if (string=? (ncm-track-artist (car xs)) artist-name)
                                     (cons (car xs) acc) acc))))))
              (signal-set! active-artist-sig (list artist-id artist-name))
              (signal-set! artist-tracks-sig local-matches)
              (signal-set! artist-loading-sig #t)
              (signal-set! status-sig (string-append "Loading artist: " artist-name "..."))
              (switch-view! 'artist)
              (if live-fetch?
                  (ui-spawn-async
                    (lambda ()
                      (let ((ts (ncm-artist-tracks artist-id artist-name 30)))
                        (ui-enqueue-main!
                          (lambda ()
                            (if (= my-seq artist-seq)
                                (begin
                                  (signal-set! artist-loading-sig #f)
                                  (if (pair? ts)
                                      (begin
                                        (signal-set! artist-tracks-sig ts)
                                        (signal-set! status-sig
                                          (string-append artist-name " · " (number->string (length ts)) " tracks")))
                                      (signal-set! status-sig
                                        (string-append artist-name " · local catalog")))))))))
                    #f)
                  (signal-set! artist-loading-sig #f))))))

    (define (open-album! album-id album-name artist-id artist-name cover-url)
      (if (and (string? album-name) (> (string-length album-name) 0))
          (begin
            (set! album-seq (+ album-seq 1))
            (let* ((my-seq album-seq)
                   (pool (append (untrack (lambda () (signal-get tracks-sig)))
                                 (untrack (lambda () (signal-get artist-tracks-sig)))))
                   (local-matches
                     (let loop ((xs pool) (seen '()) (acc '()))
                       (if (null? xs) (reverse acc)
                           (let* ((tr (car xs)) (tid (ncm-track-id tr)))
                             (if (and (string=? (ncm-track-album tr) album-name)
                                      (not (memv tid seen)))
                                 (loop (cdr xs) (cons tid seen) (cons tr acc))
                                 (loop (cdr xs) seen acc)))))))
              (let ((init-cover (if (> (string-length cover-url) 0)
                                    cover-url
                                    (if (pair? local-matches)
                                        (ncm-track-cover-url (car local-matches))
                                        ""))))
                (signal-set! active-album-sig (list album-id album-name artist-id artist-name init-cover))
                (signal-set! album-tracks-sig local-matches)
                (signal-set! album-loading-sig #t)
                (signal-set! status-sig (string-append "Loading album: " album-name "..."))
                (switch-view! 'album)
                (if live-fetch?
                    (ui-spawn-async
                      (lambda ()
                        (let* ((ts (ncm-album-tracks album-id album-name artist-name))
                               (best-cover (if (> (string-length init-cover) 0)
                                               init-cover
                                               (if (pair? ts) (ncm-track-cover-url (car ts)) ""))))
                          (ui-enqueue-main!
                            (lambda ()
                              (if (= my-seq album-seq)
                                  (begin
                                    (signal-set! album-loading-sig #f)
                                    (if (and (= (string-length init-cover) 0)
                                             (> (string-length best-cover) 0))
                                        (signal-set! active-album-sig
                                          (list album-id album-name artist-id artist-name best-cover)))
                                    (if (pair? ts)
                                        (begin
                                          (signal-set! album-tracks-sig ts)
                                          (signal-set! status-sig
                                            (string-append album-name " · " (number->string (length ts)) " tracks")))
                                        (signal-set! status-sig
                                          (string-append album-name " · local catalog")))))))))
                      #f)
                    (signal-set! album-loading-sig #f)))))))

    (define (load-chart! chart-id label)
      (signal-set! chart-name-sig label)
      (signal-set! selected-artist "ALL ARTISTS")
      (signal-set! status-sig (string-append "Fetching " label "..."))
      (ui-spawn-async
        (lambda ()
          (let ((ts (ncm-playlist chart-id 25)))
            (ui-enqueue-main!
              (lambda ()
                (if (pair? ts)
                    (begin
                      (signal-set! tracks-sig ts)
                      (signal-set! status-sig
                        (string-append label " · " (number->string (length ts)) " tracks loaded")))
                    (signal-set! status-sig "Offline catalog active"))))))
        #f))

    (define (run-search!)
      (let ((q (untrack (lambda () (text-buffer-text search-buf)))))
        (if (> (string-length q) 0)
            (begin
              (signal-set! status-sig (string-append "Searching for \"" q "\"..."))
              (ui-spawn-async
                (lambda ()
                  (let ((ts (ncm-search q 25)))
                    (ui-enqueue-main!
                      (lambda ()
                        (if (pair? ts)
                            (begin
                              (signal-set! tracks-sig ts)
                              (signal-set! chart-name-sig (string-append "SEARCH · " q))
                              (signal-set! selected-artist "ALL ARTISTS")
                              (signal-set! col-tab-sig 'overview)
                              (switch-view! 'collection)
                              (signal-set! status-sig
                                (string-append "Found " (number->string (length ts)) " tracks for \"" q "\"")))
                            (signal-set! status-sig "No results found"))))))
                #f)))))

    ;; ---- Nune UI Building Blocks --------------------------------------
    (define (nune-pivot-item sym label)
      (pressable
        (lambda (_) (switch-view! sym))
        (lambda (h _a _f)
          `(box (direction column gap 4 padding (0 4)
                 while-hover ((translate-y -1.5))
                 while-tap ((scale 0.96))
                 transition (,nune-spring-snappy))
             (text (font-size 30.0 weight 300 wrap none
                    color ,(lambda ()
                             (cond
                               ((eq? (signal-get view-sig) sym) (ncol dark-sig 'text))
                               ((signal-get h) (ncol dark-sig 'muted))
                               (else (ncol dark-sig 'subtle)))))
                   ,label)
             (box (height 3
                   bg ,(lambda () (if (eq? (signal-get view-sig) sym) NUNE-ORANGE 0))
                   bg2 ,(lambda () (if (eq? (signal-get view-sig) sym) NUNE-MAGENTA 0))
                   grad-dir 1))))))

    (define (col-subtab-item sym label)
      (pressable
        (lambda (_) (signal-set! col-tab-sig sym))
        (lambda (h _a _f)
          `(box (direction column gap 3 padding (4 8)
                 while-hover ((translate-y -1.0))
                 while-tap ((scale 0.96))
                 transition (,nune-spring-snappy))
             (text (font-size 12.0
                    weight ,(lambda () (if (eq? (signal-get col-tab-sig) sym) 700 500))
                    wrap none
                    color ,(lambda ()
                             (cond
                               ((eq? (signal-get col-tab-sig) sym) NUNE-MAGENTA)
                               ((signal-get h) (ncol dark-sig 'text))
                               (else (ncol dark-sig 'muted)))))
                   ,label)
             (box (height 2
                   bg ,(lambda () (if (eq? (signal-get col-tab-sig) sym) NUNE-MAGENTA 0))))))))

    (define (nune-cover-tile size cover-sig title-fn artist-fn color-idx)
      (canvas size size
        (lambda (p w h)
          (let ((cid (signal-get cover-sig)))
            (if (> cid 0)
                (painter-image! p cid 0.0 0.0 w h)
                (begin
                  (painter-quad! p 0.0 0.0 w h (nune-accent-for-idx color-idx) 0.0)
                  (painter-quad! p 0.0 (* h 0.56) w (* h 0.44) #x00000048 0.0)
                  (painter-quad! p 0.0 0.0 6.0 h NUNE-ORANGE 0.0)
                  (painter-text! p (title-fn) 16.0 (- h 48.0)
                                 16.0 #xFFFFFFFF (- w 28.0))
                  (painter-text! p (artist-fn) 16.0 (- h 24.0)
                                 12.0 #xFFFFFFCC (- w 28.0))))))))

    ;; Compact square thumbnail backed by the shared cover cache
    (define (nune-thumb-tile size cov-url label)
      (let ((cov-sig (get-cover-sig cov-url))
            (fallback-col (nune-accent-for-idx (string-hash-idx label)))
            (mono (if (> (string-length label) 0) (substring label 0 1) "♪")))
        `(box (width ,size height ,size flex-shrink 0 clip #t)
           ,(canvas size size
              (lambda (p w h)
                (let ((cid (signal-get cov-sig)))
                  (if (> cid 0)
                      (painter-image! p cid 0.0 0.0 w h)
                      (begin
                        (painter-quad! p 0.0 0.0 w h fallback-col 0.0)
                        (painter-text! p mono (* w 0.30) (* h 0.28)
                                       (* h 0.42) #xFFFFFFFF (* w 0.65))))))))))

    ;; Reusable clickable link chip (for jumping to Artist or Album from any song)
    (define (nune-link-text label font-sz color-fn on-click)
      (pressable
        (lambda (_) (on-click))
        (lambda (h _a _f)
          `(box (padding (2 4)
                 bg ,(lambda () (if (signal-get h) (ncol dark-sig 'surface-hi) 0)))
             (text (font-size ,font-sz weight 500 wrap none
                    color ,(lambda () (if (signal-get h) NUNE-MAGENTA (color-fn))))
                   ,label)))))

    ;; Reusable Metro Album Card (loads real cover art; clicking jumps to Album Detail view)
    (define (nune-album-card al-entry tile-size)
      (let* ((al-id   (list-ref al-entry 0))
             (al-name (list-ref al-entry 1))
             (ar-id   (list-ref al-entry 2))
             (ar-name (list-ref al-entry 3))
             (cov-url (list-ref al-entry 4))
             (cnt     (list-ref al-entry 5))
             (cov-sig (get-cover-sig cov-url))
             (badge   (string-append (number->string cnt) (if (= cnt 1) " TRACK" " TRACKS")))
             (accent  (nune-accent-for-idx (string-hash-idx al-name))))
        (pressable
          (lambda (_) (open-album! al-id al-name ar-id ar-name cov-url))
          (lambda (_h _a _f)
            `(box (width ,tile-size height ,tile-size flex-shrink 0 clip #t
                   while-hover ((scale 1.04) (translate-y -3.0))
                   while-tap ((scale 0.95)))
               ,(canvas tile-size tile-size
                  (lambda (p w h)
                    (let ((cid (signal-get cov-sig)))
                      (if (> cid 0)
                          (painter-image! p cid 0.0 0.0 w h)
                          (painter-quad! p 0.0 0.0 w h accent 0.0))
                      (painter-quad! p 6.0 6.0 66.0 18.0 #x00000080 2.0)
                      (painter-text! p badge 10.0 9.0 9.5 #xFFFFFFEE 58.0)
                      (painter-quad! p 0.0 (- h 46.0) w 46.0 #x000000B0 0.0)
                      (painter-text! p al-name 10.0 (- h 40.0) 12.5 #xFFFFFFFF (- w 20.0))
                      (painter-text! p ar-name 10.0 (- h 20.0) 10.5 #xFFFFFFCC (- w 20.0))))))))))

    ;; Reusable Metro Artist Card (fixed non-shrinking avatar + clipped text + cover art)
    (define (nune-artist-card ar-entry)
      (let ((ar-id    (list-ref ar-entry 0))
            (ar-name  (list-ref ar-entry 1))
            (top-al   (list-ref ar-entry 2))
            (cnt      (list-ref ar-entry 3))
            (cov-url  (list-ref ar-entry 4)))
        (pressable
          (lambda (_) (open-artist! ar-id ar-name))
          (lambda (h _a _f)
            `(box (width 208 height 84 flex-shrink 0 padding 12 direction row align center gap 12 clip #t
                   bg ,(lambda () (if (signal-get h) (ncol dark-sig 'hover) (ncol dark-sig 'surface)))
                   border-width 1.0 border-color ,(lambda () (ncol dark-sig 'border))
                   while-hover ((scale 1.03) (translate-y -2.0))
                   while-tap ((scale 0.96)))
               ,(nune-thumb-tile 48 cov-url ar-name)
               (box (width 124 flex-shrink 0 direction column gap 4 clip #t)
                 (text (font-size 13.0 weight 700 wrap none
                        color ,(lambda () (ncol dark-sig 'text)))
                       ,ar-name)
                 (text (font-size 11.0 wrap none
                        color ,(lambda () (ncol dark-sig 'muted)))
                       ,(string-append (number->string cnt)
                                       (if (= cnt 1) " track · " " tracks · ")
                                       top-al))))))))

    ;; ---- View 1: quickplay (Metro Tile Wall + Search + Top Tracks) ----
    (define (build-quickplay-view)
      (let ((dir (untrack (lambda () (signal-get pivot-dir-sig)))))
        `(box (flex 1 direction column gap 20 padding (8 32 16 32)
               ,@(nune-enter (* 42.0 dir) 0.0 1.0 nune-metro-decel))
           ;; Top Search & Status Bar
           (box (height 36 flex-shrink 0 direction row align center gap 12)
             (box (width 360 height 36 direction row align center padding (0 10)
                   bg ,(lambda () (ncol dark-sig 'surface))
                   border-width 1.0 border-color ,(lambda () (ncol dark-sig 'border)))
               ,(ui-icon 9 14 (lambda () (ncol dark-sig 'muted)))
               (box (flex 1)
                 ,(ui-text-input search-buf "search artists, albums, songs..." #t)))
             ,(pressable (lambda (_) (run-search!))
                (lambda (_h _a _f)
                  `(box (height 36 padding (0 18) align center justify center
                         bg ,NUNE-ORANGE bg2 ,NUNE-MAGENTA grad-dir 1
                         while-hover ((scale 1.03))
                         while-tap ((scale 0.96))
                         transition (,nune-spring-snappy))
                     (text (font-size 12.0 weight 700 wrap none color #xFFFFFFFF)
                           "SEARCH"))))
             (box (flex 1))
             (text (font-size 11.0 weight 600 wrap none
                    color ,(lambda () (ncol dark-sig 'muted)))
                   ,(lambda () (signal-get status-sig))))

           ;; Asymmetric Metro Tile Grid
           (box (flex 1 direction row gap 24 clip #t)
             ;; Left Column: Featured Hero Tile + Quickplay Charts
             (box (width 320 direction column gap 12)
               (text (font-size 11.0 weight 700 wrap none
                      color ,(lambda () (ncol dark-sig 'muted)))
                     "FEATURED · NOW SPINNING")
               ,(pressable
                  (lambda (_)
                    (switch-view! 'nowplaying)
                    (if (and (<= audio-handle 0)
                             (not (untrack (lambda () (signal-get playing-sig)))))
                        (play-from-list! (untrack (lambda () (signal-get queue-sig)))
                                         (untrack (lambda () (signal-get current-idx-sig))))))
                  (lambda (_h _a _f)
                    `(box (width 320 height 220 direction column justify space-between padding 20
                           bg ,NUNE-ORANGE bg2 ,NUNE-MAGENTA grad-dir 1
                           ,@(nune-enter 0.0 14.0 0.96 nune-spring-smooth)
                           while-hover ((scale 1.02) (translate-y -2.0))
                           while-tap ((scale 0.975)))
                       (box (direction row justify space-between align center)
                         (text (font-size 11.0 weight 700 wrap none color #xFFFFFFCC)
                               "NUNE CLOUD STREAM")
                         ,(nune-mini-eq))
                       (box (direction column gap 4)
                         (text (font-size 28.0 weight 300 wrap none color #xFFFFFFFF)
                               ,(lambda () (ncm-track-title (current-track))))
                         (text (font-size 14.0 weight 600 wrap none color #xFFFFFFDD)
                               ,(lambda () (string-append (ncm-track-artist (current-track))
                                                          " · "
                                                          (ncm-track-album (current-track)))))))))
               (text (font-size 11.0 weight 700 wrap none
                      color ,(lambda () (ncol dark-sig 'muted)))
                     "CHARTS · 排行榜")
               (box (direction row flex-wrap wrap gap 8)
                 ,@(map (lambda (entry)
                          (let ((cid (car entry))
                                (lbl (cadr entry))
                                (sub (list-ref entry 2))
                                (col (list-ref entry 3)))
                            (pressable
                              (lambda (_) (load-chart! cid lbl))
                              (lambda (_h _a _f)
                                `(box (width 156 height 66 padding 10 direction column justify space-between
                                       bg ,col
                                       while-hover ((scale 1.03) (translate-y -2.0))
                                       while-tap ((scale 0.96))
                                       transition (,nune-spring-snappy))
                                   (text (font-size 13.0 weight 700 wrap none color #xFFFFFFFF) ,lbl)
                                   (text (font-size 10.0 weight 500 wrap none color #xFFFFFFCC) ,sub))))))
                        (list (list ncm-chart-hot      "热歌榜" "HOT 50"       #xED008CFF)
                              (list ncm-chart-new      "新歌榜" "NEW RELEASES" #xF36F21FF)
                              (list ncm-chart-soaring  "飙升榜" "SOARING"      #x6A1B9AFF)
                              (list ncm-chart-original "原创榜" "ORIGINAL"     #x0078D4FF)))))

             ;; Right Column: Live Playlist (click title to play, click artist/album to jump!)
             (box (flex 1 direction column gap 10 clip #t)
               (box (height 18 flex-shrink 0 direction row justify space-between align center)
                 (text (font-size 11.0 weight 700 wrap none
                        color ,(lambda () (ncol dark-sig 'muted)))
                       ,(lambda () (signal-get chart-name-sig)))
                 (text (font-size 11.0 weight 600 wrap none color ,NUNE-MAGENTA)
                       "CLICK TRACK TO PLAY · ARTIST / ALBUM TO EXPLORE"))
               ,(nune-scroll-box (lambda () (max 140.0 (- (body-h) 114.0))) 2
                  (ui-for
                    (make-computed
                      (lambda ()
                        (let loop ((xs (signal-get tracks-sig)) (i 0) (acc '()))
                          (if (or (null? xs) (>= i 15))
                              (reverse acc)
                              (loop (cdr xs) (+ i 1) (cons (cons i (car xs)) acc))))))
                    (lambda (p) (ncm-track-id (cdr p)))
                    (lambda (pair-sig)
                      (let* ((p (untrack (lambda () (signal-get pair-sig))))
                             (idx (car p))
                             (tr (cdr p)))
                        `(box (direction row align center justify space-between height 42 padding (0 10) gap 10
                               while-hover ((translate-x 3.0))
                               transition (,nune-spring-snappy)
                               bg ,(lambda ()
                                     (if (is-current-track? tr) (ncol dark-sig 'surface-hi) 0)))
                           ;; Left clickable Play area (index + title)
                           ,(pressable
                              (lambda (_) (play-track-at! (car (untrack (lambda () (signal-get pair-sig))))))
                              (lambda (h _a _f)
                                `(box (flex 1 direction row align center gap 10 clip #t
                                       padding (4 0)
                                       while-tap ((scale 0.99)))
                                   (box (width 3 height 20
                                         bg ,(lambda () (if (is-current-track? tr) NUNE-MAGENTA 0))))
                                   (text (font-size 12.0 weight 700 wrap none
                                          color ,(lambda ()
                                                   (if (is-current-track? tr)
                                                       NUNE-MAGENTA
                                                       (ncol dark-sig 'muted))))
                                         ,(lambda () (format-track-num (car (signal-get pair-sig)))))
                                   ,(nune-thumb-tile 28 (ncm-track-cover-url tr) (ncm-track-title tr))
                                   (text (font-size 13.0 weight 600 wrap none
                                          color ,(lambda ()
                                                   (cond
                                                     ((is-current-track? tr) NUNE-MAGENTA)
                                                     ((signal-get h) NUNE-ORANGE)
                                                     (else (ncol dark-sig 'text)))))
                                         ,(ncm-track-title tr)))))
                           ;; Middle clickable Artist + Album deep-links
                           (box (direction row align center gap 6)
                             ,(nune-link-text (ncm-track-artist tr) 11.0
                                (lambda () (ncol dark-sig 'muted))
                                (lambda () (open-artist! (ncm-track-artist-id tr)
                                                         (ncm-track-artist tr))))
                             (text (font-size 10.0 wrap none color ,(lambda () (ncol dark-sig 'subtle))) "·")
                             ,(nune-link-text (ncm-track-album tr) 11.0
                                (lambda () (ncol dark-sig 'muted))
                                (lambda () (open-album! (ncm-track-album-id tr)
                                                        (ncm-track-album tr)
                                                        (ncm-track-artist-id tr)
                                                        (ncm-track-artist tr)
                                                        (ncm-track-cover-url tr)))))
                           (text (font-size 11.0 wrap none
                                  color ,(lambda () (ncol dark-sig 'muted)))
                                 ,(ncm-format-ms (ncm-track-duration-ms tr)))))))))))))

    ;; ---- View 2: collection (Metro Multi-Mode Library Browser) --------
    (define (build-collection-view)
      (define unique-artists
        (make-computed (lambda () (extract-artists (signal-get tracks-sig)))))
      (define unique-albums
        (make-computed (lambda () (extract-albums (signal-get tracks-sig)))))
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
      (define filtered-albums
        (make-computed
          (lambda ()
            (extract-albums (map cdr (signal-get filtered-tracks))))))
      (define favorite-tracks
        (make-computed
          (lambda ()
            (let ((liked (signal-get liked-ids-sig)))
              (let loop ((xs (signal-get tracks-sig)) (i 0) (acc '()))
                (if (null? xs) (reverse acc)
                    (let ((tr (car xs)))
                      (if (memv (ncm-track-id tr) liked)
                          (loop (cdr xs) (+ i 1) (cons (cons i tr) acc))
                          (loop (cdr xs) (+ i 1) acc)))))))))

      (let ((dir (untrack (lambda () (signal-get pivot-dir-sig)))))
        `(box (flex 1 direction column gap 12 padding (6 32 14 32) clip #t
               ,@(nune-enter (* 48.0 dir) 0.0 1.0 nune-metro-decel))
           ;; Collection Sub-Navigation Bar (ALL | ARTISTS | ALBUMS | SONGS | FAVORITES)
           (box (height 32 flex-shrink 0 direction row align center justify space-between)
             (box (direction row align center gap 8)
               ,(col-subtab-item 'overview  "ALL · 三栏")
               ,(col-subtab-item 'artists   "ARTISTS · 艺术家")
               ,(col-subtab-item 'albums    "ALBUMS · 专辑")
               ,(col-subtab-item 'songs     "SONGS · 单曲")
               ,(col-subtab-item 'favorites "FAVORITES · 收藏"))
             (text (font-size 11.0 weight 600 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                   ,(lambda () (signal-get chart-name-sig))))

           ;; Sub-view A: Classic 3-Column Browser (ARTISTS | ALBUMS | SONGS)
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab-sig) 'overview)))
              (lambda ()
                `(box (flex 1 direction row gap 22 clip #t)
                   ;; Column 1: ARTISTS
                   (box (width 196 flex-shrink 0 direction column gap 8 clip #t)
                     (box (height 20 flex-shrink 0 direction row justify space-between align center)
                       (text (font-size 11.0 weight 700 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                             "ARTISTS")
                       ,(ui-show (make-computed (lambda () (not (string=? (signal-get selected-artist) "ALL ARTISTS"))))
                          (lambda ()
                            (pressable
                              (lambda (_)
                                (let* ((sel (untrack (lambda () (signal-get selected-artist))))
                                       (ars (untrack (lambda () (signal-get unique-artists))))
                                       (hit (let loop ((xs ars))
                                              (cond ((null? xs) #f)
                                                    ((string=? (list-ref (car xs) 1) sel) (car xs))
                                                    (else (loop (cdr xs)))))))
                                  (open-artist! (if hit (list-ref hit 0) 0) sel)))
                              (lambda (_h _a _f)
                                `(box (padding (2 6) bg ,NUNE-MAGENTA
                                       while-hover ((scale 1.05))
                                       while-tap ((scale 0.94))
                                       transition (,nune-spring-snappy))
                                   (text (font-size 10.0 weight 700 wrap none color #xFFFFFFFF)
                                         "PROFILE →")))))))
                     ,(nune-scroll-box (lambda () (max 140.0 (- (body-h) 96.0))) 2
                        (pressable
                          (lambda (_) (signal-set! selected-artist "ALL ARTISTS"))
                          (lambda (h _a _f)
                            `(box (height 30 padding (0 8) justify center
                                   bg ,(lambda () (if (signal-get h) (ncol dark-sig 'hover) 0)))
                               (text (font-size 13.0
                                      weight ,(lambda () (if (string=? (signal-get selected-artist) "ALL ARTISTS") 700 400))
                                      wrap none
                                      color ,(lambda ()
                                               (if (string=? (signal-get selected-artist) "ALL ARTISTS")
                                                   NUNE-MAGENTA
                                                   (ncol dark-sig 'text))))
                                     "ALL ARTISTS"))))
                        (ui-for unique-artists
                          (lambda (ar) (list-ref ar 1))
                          (lambda (ar-sig)
                            (let* ((ar (untrack (lambda () (signal-get ar-sig))))
                                   (ar-id (list-ref ar 0))
                                   (ar-name (list-ref ar 1)))
                              `(box (height 30 direction row align center justify space-between padding (0 6)
                                     bg ,(lambda ()
                                           (if (string=? (signal-get selected-artist) ar-name)
                                               (ncol dark-sig 'surface-hi) 0)))
                                 ,(pressable
                                    (lambda (_) (signal-set! selected-artist ar-name))
                                    (lambda (h _a _f)
                                      `(box (flex 1 height 30 justify center clip #t)
                                         (text (font-size 13.0
                                                weight ,(lambda () (if (string=? (signal-get selected-artist) ar-name) 700 400))
                                                wrap none
                                                color ,(lambda ()
                                                         (cond
                                                           ((string=? (signal-get selected-artist) ar-name) NUNE-MAGENTA)
                                                           ((signal-get h) NUNE-ORANGE)
                                                           (else (ncol dark-sig 'text)))))
                                               ,ar-name))))
                                 ,(pressable
                                    (lambda (_) (open-artist! ar-id ar-name))
                                    (lambda (h _a _f)
                                      `(box (padding (2 5)
                                             bg ,(lambda () (if (signal-get h) NUNE-MAGENTA 0)))
                                         (text (font-size 11.0 weight 700 wrap none
                                                color ,(lambda () (if (signal-get h) #xFFFFFFFF (ncol dark-sig 'subtle))))
                                               "→"))))))))))

                   ;; Column 2: ALBUMS (2-column scrollable Metro Square Tile Grid; click -> Album View)
                   (box (width 256 flex-shrink 0 direction column gap 8 clip #t)
                     (box (height 20 flex-shrink 0 justify center)
                       (text (font-size 11.0 weight 700 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                             "ALBUMS · CLICK TO OPEN"))
                     ,(nune-scroll-box (lambda () (max 140.0 (- (body-h) 96.0))) 0
                        (ui-for
                          (make-computed (lambda () (chunk-rows (signal-get filtered-albums) 2)))
                          (lambda (row) (list-ref (car row) 1))
                          (lambda (row-sig)
                            (let ((row (untrack (lambda () (signal-get row-sig)))))
                              `(box (direction row flex-shrink 0 gap 10 margin (0 0 10 0))
                                 ,@(map (lambda (al) (nune-album-card al 116)) row)))))))

                   ;; Column 3: SONGS (scrollable; click title to play, artist/album to jump!)
                   (box (flex 1 direction column gap 8 clip #t)
                     (box (height 20 flex-shrink 0 justify center)
                       (text (font-size 11.0 weight 700 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                             "SONGS"))
                     ,(nune-scroll-box (lambda () (max 140.0 (- (body-h) 96.0))) 2
                        (ui-for filtered-tracks
                          (lambda (p) (ncm-track-id (cdr p)))
                          (lambda (pair-sig)
                            (let* ((p (untrack (lambda () (signal-get pair-sig))))
                                   (idx (car p))
                                   (tr (cdr p)))
                              `(box (direction row align center justify space-between height 36 padding (0 8) gap 8
                                     while-hover ((translate-x 3.0))
                                     transition (,nune-spring-snappy)
                                     bg ,(lambda () (if (is-current-track? tr) (ncol dark-sig 'surface-hi) 0)))
                                 ,(pressable
                                    (lambda (_) (play-track-at! (car (untrack (lambda () (signal-get pair-sig))))))
                                    (lambda (h _a _f)
                                      `(box (flex 1 direction row align center gap 8 clip #t padding (4 0))
                                         ,(nune-thumb-tile 24 (ncm-track-cover-url tr) (ncm-track-title tr))
                                         (text (font-size 13.0
                                                weight ,(lambda () (if (is-current-track? tr) 700 400))
                                                wrap none
                                                color ,(lambda ()
                                                         (cond
                                                           ((is-current-track? tr) NUNE-MAGENTA)
                                                           ((signal-get h) NUNE-ORANGE)
                                                           (else (ncol dark-sig 'text)))))
                                               ,(ncm-track-title tr)))))
                                 ,(nune-link-text (ncm-track-artist tr) 11.0
                                    (lambda () (ncol dark-sig 'muted))
                                    (lambda () (open-artist! (ncm-track-artist-id tr) (ncm-track-artist tr))))
                                 ,(nune-link-text (ncm-track-album tr) 11.0
                                    (lambda () (ncol dark-sig 'subtle))
                                    (lambda () (open-album! (ncm-track-album-id tr) (ncm-track-album tr)
                                                            (ncm-track-artist-id tr) (ncm-track-artist tr)
                                                            (ncm-track-cover-url tr))))
                                 (text (font-size 11.0 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                                       ,(ncm-format-ms (ncm-track-duration-ms tr))))))))))))

           ;; Sub-view B: Dedicated ARTISTS Grid
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab-sig) 'artists)))
              (lambda ()
                (nune-scroll-box (lambda () (max 140.0 (- (body-h) 68.0))) 0
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get unique-artists) 5)))
                    (lambda (row) (list-ref (car row) 1))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 12 margin (0 0 12 0))
                           ,@(map nune-artist-card row))))))))

           ;; Sub-view C: Dedicated ALBUMS Wall
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab-sig) 'albums)))
              (lambda ()
                (nune-scroll-box (lambda () (max 140.0 (- (body-h) 68.0))) 0
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get unique-albums) 6)))
                    (lambda (row) (list-ref (car row) 1))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 14 margin (0 0 14 0))
                           ,@(map (lambda (al) (nune-album-card al 172)) row))))))))

           ;; Sub-view D: Dedicated SONGS Full Table
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab-sig) 'songs)))
              (lambda ()
                (nune-scroll-box (lambda () (max 140.0 (- (body-h) 68.0))) 2
                  (ui-for
                      (make-computed
                        (lambda ()
                          (let loop ((xs (signal-get tracks-sig)) (i 0) (acc '()))
                            (if (null? xs) (reverse acc)
                                (loop (cdr xs) (+ i 1) (cons (cons i (car xs)) acc))))))
                      (lambda (p) (ncm-track-id (cdr p)))
                      (lambda (pair-sig)
                        (let* ((p (untrack (lambda () (signal-get pair-sig))))
                               (idx (car p))
                               (tr (cdr p)))
                          `(box (direction row align center justify space-between height 38 padding (0 12) gap 14
                                 while-hover ((translate-x 4.0))
                                 transition (,nune-spring-snappy)
                                 bg ,(lambda () (if (is-current-track? tr) (ncol dark-sig 'surface-hi) 0)))
                             ,(pressable
                                (lambda (_) (play-track-at! (car (untrack (lambda () (signal-get pair-sig))))))
                                (lambda (h _a _f)
                                  `(box (flex 1 direction row align center gap 12 clip #t padding (4 0))
                                     (text (font-size 11.0 weight 700 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                                           ,(lambda () (format-track-num (car (signal-get pair-sig)))))
                                     ,(nune-thumb-tile 26 (ncm-track-cover-url tr) (ncm-track-title tr))
                                     (text (font-size 13.0 weight 600 wrap none
                                            color ,(lambda ()
                                                     (cond
                                                       ((is-current-track? tr) NUNE-MAGENTA)
                                                       ((signal-get h) NUNE-ORANGE)
                                                       (else (ncol dark-sig 'text)))))
                                           ,(ncm-track-title tr)))))
                             (box (width 200 direction row align center clip #t)
                               ,(nune-link-text (ncm-track-artist tr) 12.0
                                  (lambda () (ncol dark-sig 'muted))
                                  (lambda () (open-artist! (ncm-track-artist-id tr) (ncm-track-artist tr)))))
                             (box (width 220 direction row align center clip #t)
                               ,(nune-link-text (ncm-track-album tr) 12.0
                                  (lambda () (ncol dark-sig 'muted))
                                  (lambda () (open-album! (ncm-track-album-id tr) (ncm-track-album tr)
                                                          (ncm-track-artist-id tr) (ncm-track-artist tr)
                                                          (ncm-track-cover-url tr)))))
                             (text (font-size 12.0 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                                   ,(ncm-format-ms (ncm-track-duration-ms tr))))))))))

           ;; Sub-view E: FAVORITES
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab-sig) 'favorites)))
              (lambda ()
                (nune-scroll-box (lambda () (max 140.0 (- (body-h) 68.0))) 4
                  (ui-for favorite-tracks
                      (lambda (p) (ncm-track-id (cdr p)))
                      (lambda (pair-sig)
                        (let* ((p (untrack (lambda () (signal-get pair-sig))))
                               (idx (car p))
                               (tr (cdr p)))
                          `(box (direction row align center justify space-between height 40 padding (0 12) gap 12
                                 while-hover ((translate-x 4.0))
                                 transition (,nune-spring-snappy)
                                 bg ,(lambda () (if (is-current-track? tr) (ncol dark-sig 'surface-hi) 0)))
                             ,(pressable
                                (lambda (_) (play-track-at! (car (untrack (lambda () (signal-get pair-sig))))))
                                (lambda (h _a _f)
                                  `(box (flex 1 direction row align center gap 10 clip #t padding (4 0))
                                     (text (font-size 14.0 weight 700 wrap none color ,NUNE-MAGENTA) "♥")
                                     ,(nune-thumb-tile 26 (ncm-track-cover-url tr) (ncm-track-title tr))
                                     (text (font-size 13.0 weight 600 wrap none
                                            color ,(lambda ()
                                                     (cond
                                                       ((is-current-track? tr) NUNE-MAGENTA)
                                                       ((signal-get h) NUNE-ORANGE)
                                                       (else (ncol dark-sig 'text)))))
                                           ,(ncm-track-title tr)))))
                             ,(nune-link-text (ncm-track-artist tr) 12.0
                                (lambda () (ncol dark-sig 'muted))
                                (lambda () (open-artist! (ncm-track-artist-id tr) (ncm-track-artist tr))))
                             ,(nune-link-text (ncm-track-album tr) 12.0
                                (lambda () (ncol dark-sig 'muted))
                                (lambda () (open-album! (ncm-track-album-id tr) (ncm-track-album tr)
                                                        (ncm-track-artist-id tr) (ncm-track-artist tr)
                                                        (ncm-track-cover-url tr))))
                             (text (font-size 12.0 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                                   ,(ncm-format-ms (ncm-track-duration-ms tr)))))))))))))

    ;; ---- View 3: artist (Artist Profile: Albums + Top Songs) ----------
    (define (build-artist-view)
      (define artist-albums
        (make-computed (lambda () (extract-albums (signal-get artist-tracks-sig)))))
      (let* ((dir (untrack (lambda () (signal-get pivot-dir-sig))))
             (ar-info (untrack (lambda () (signal-get active-artist-sig))))
             (ar-name (list-ref ar-info 1)))
        `(box (flex 1 direction column gap 18 padding (12 36 16 36) clip #t
               ,@(nune-enter (* 48.0 dir) 0.0 1.0 nune-metro-decel))
           ;; Top Breadcrumb + Metro Artist Header
           (box (height 94 flex-shrink 0 direction row align center justify space-between)
             (box (direction row align center gap 16)
               ,(let ((art-sig (make-computed
                                 (lambda ()
                                   (let ((ts (signal-get artist-tracks-sig)))
                                     (if (pair? ts)
                                         (signal-get (get-cover-sig (ncm-track-cover-url (car ts))))
                                         -1))))))
                  `(box (width 72 height 72 flex-shrink 0 clip #t)
                     ,(canvas 72 72
                        (lambda (p w h)
                          (let ((cid (signal-get art-sig)))
                            (if (> cid 0)
                                (painter-image! p cid 0.0 0.0 w h)
                                (begin
                                  (painter-quad! p 0.0 0.0 w h (nune-accent-for-idx (string-hash-idx ar-name)) 0.0)
                                  (painter-text! p (if (> (string-length ar-name) 0) (substring ar-name 0 1) "♪")
                                                 22.0 18.0 30.0 #xFFFFFFFF 40.0))))))))
               (box (direction column gap 6)
               ,(pressable (lambda (_) (switch-view! (untrack (lambda () (signal-get prev-view-sig)))))
                  (lambda (h _a _f)
                    `(text (font-size 11.0 weight 700 wrap none
                            color ,(lambda () (if (signal-get h) NUNE-MAGENTA (ncol dark-sig 'muted))))
                           "← BACK")))
               (text (font-size 38.0 weight 300 wrap none
                      color ,(lambda () (ncol dark-sig 'text)))
                     ,(lambda () (list-ref (signal-get active-artist-sig) 1)))
               (text (font-size 12.0 weight 500 wrap none
                      color ,(lambda () (ncol dark-sig 'muted)))
                     ,(lambda ()
                        (let ((ts (signal-get artist-tracks-sig))
                              (als (signal-get artist-albums)))
                          (if (signal-get artist-loading-sig)
                              "Loading artist catalog..."
                              (string-append (number->string (length als)) " albums  ·  "
                                             (number->string (length ts)) " top tracks"))))))
             )
             ;; Play All / Shuffle Actions
             (box (direction row align center gap 10)
               ,(pressable
                  (lambda (_)
                    (let ((ts (untrack (lambda () (signal-get artist-tracks-sig)))))
                      (if (pair? ts) (play-from-list! ts 0))))
                  (lambda (_h _a _f)
                    `(box (height 36 padding (0 20) align center justify center
                           bg ,NUNE-ORANGE bg2 ,NUNE-MAGENTA grad-dir 1
                           while-hover ((scale 1.04))
                           while-tap ((scale 0.95))
                           transition (,nune-spring-snappy))
                       (text (font-size 12.0 weight 700 wrap none color #xFFFFFFFF) "▶ PLAY ALL"))))
               ,(pressable
                  (lambda (_)
                    (signal-set! shuffle-sig #t)
                    (let ((ts (untrack (lambda () (signal-get artist-tracks-sig)))))
                      (if (pair? ts) (play-from-list! ts 0))))
                  (lambda (h _a _f)
                    `(box (height 36 padding (0 16) align center justify center
                           bg ,(lambda () (if (signal-get h) (ncol dark-sig 'hover) (ncol dark-sig 'surface)))
                           border-width 1.0 border-color ,(lambda () (ncol dark-sig 'border))
                           while-hover ((scale 1.03))
                           while-tap ((scale 0.96))
                           transition (,nune-spring-snappy))
                       (text (font-size 12.0 weight 700 wrap none
                              color ,(lambda () (ncol dark-sig 'text)))
                             "SHUFFLE"))))))

           ;; Body: Left Albums Grid + Right Top Songs List
           (box (flex 1 direction row gap 28 clip #t)
             ;; Albums by Artist
             (box (width 326 flex-shrink 0 direction column gap 10 clip #t)
               (box (height 18 flex-shrink 0 justify center)
                 (text (font-size 11.0 weight 700 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                       "ALBUMS"))
               ,(nune-scroll-box (lambda () (max 140.0 (- (body-h) 172.0))) 0
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get artist-albums) 2)))
                    (lambda (row) (list-ref (car row) 1))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 10 margin (0 0 10 0))
                           ,@(map (lambda (al) (nune-album-card al 148)) row)))))))

             ;; Top Songs by Artist
             (box (flex 1 direction column gap 10 clip #t)
               (box (height 18 flex-shrink 0 justify center)
                 (text (font-size 11.0 weight 700 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                       "TOP SONGS"))
               ,(nune-scroll-box (lambda () (max 140.0 (- (body-h) 172.0))) 2
                  (ui-for
                    (make-computed
                      (lambda ()
                        (let loop ((xs (signal-get artist-tracks-sig)) (i 0) (acc '()))
                          (if (null? xs) (reverse acc)
                              (loop (cdr xs) (+ i 1) (cons (cons i (car xs)) acc))))))
                    (lambda (p) (ncm-track-id (cdr p)))
                    (lambda (pair-sig)
                      (let* ((p (untrack (lambda () (signal-get pair-sig))))
                             (idx (car p))
                             (tr (cdr p)))
                        `(box (direction row align center justify space-between height 38 padding (0 10) gap 12
                               while-hover ((translate-x 4.0))
                               transition (,nune-spring-snappy)
                               bg ,(lambda () (if (is-current-track? tr) (ncol dark-sig 'surface-hi) 0)))
                           ,(pressable
                              (lambda (_)
                                (play-from-list! (untrack (lambda () (signal-get artist-tracks-sig))) (car (untrack (lambda () (signal-get pair-sig))))))
                              (lambda (h _a _f)
                                `(box (flex 1 direction row align center gap 10 clip #t padding (4 0))
                                   (text (font-size 11.0 weight 700 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                                         ,(lambda () (format-track-num (car (signal-get pair-sig)))))
                                   ,(nune-thumb-tile 26 (ncm-track-cover-url tr) (ncm-track-title tr))
                                   (text (font-size 13.0 weight 600 wrap none
                                          color ,(lambda ()
                                                   (cond
                                                     ((is-current-track? tr) NUNE-MAGENTA)
                                                     ((signal-get h) NUNE-ORANGE)
                                                     (else (ncol dark-sig 'text)))))
                                         ,(ncm-track-title tr)))))
                           ,(nune-link-text (ncm-track-album tr) 11.0
                              (lambda () (ncol dark-sig 'muted))
                              (lambda () (open-album! (ncm-track-album-id tr) (ncm-track-album tr)
                                                      (ncm-track-artist-id tr) (ncm-track-artist tr)
                                                      (ncm-track-cover-url tr))))
                           (text (font-size 11.0 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                                 ,(ncm-format-ms (ncm-track-duration-ms tr)))))))))))))

    ;; ---- View 4: album (Album Detail: Artwork + Artist Link + Tracklist)
    (define (build-album-view)
      (let* ((dir (untrack (lambda () (signal-get pivot-dir-sig))))
             (al-info (untrack (lambda () (signal-get active-album-sig))))
             (al-name (list-ref al-info 1)))
        `(box (flex 1 direction row gap 36 padding (16 40 16 40) clip #t
               ,@(nune-enter (* 48.0 dir) 0.0 1.0 nune-metro-decel))
           ;; Left: Album Cover + Metadata + Play Album
           (box (width 260 direction column gap 14
                 ,@(nune-enter 0.0 14.0 0.95 nune-spring-smooth))
             ,(pressable (lambda (_) (switch-view! (untrack (lambda () (signal-get prev-view-sig)))))
                (lambda (h _a _f)
                  `(text (font-size 11.0 weight 700 wrap none
                          color ,(lambda () (if (signal-get h) NUNE-MAGENTA (ncol dark-sig 'muted))))
                         "← BACK")))
             (box (width 240 height 240
                   shadow-color #x00000055 shadow-blur 20.0 shadow-oy 8.0
                   while-hover ((scale 1.02))
                   transition (,nune-spring-smooth))
               ,(nune-cover-tile 240 album-cover-sig
                  (lambda () (list-ref (signal-get active-album-sig) 1))
                  (lambda () (list-ref (signal-get active-album-sig) 3))
                  (string-hash-idx al-name)))
             (box (direction column gap 6)
               (text (font-size 10.0 weight 700 wrap none color ,NUNE-ORANGE) "ALBUM")
               (text (font-size 24.0 weight 300 wrap none
                      color ,(lambda () (ncol dark-sig 'text)))
                     ,(lambda () (list-ref (signal-get active-album-sig) 1)))
               ;; Clickable Artist deep-link
               ,(pressable
                  (lambda (_)
                    (let ((info (untrack (lambda () (signal-get active-album-sig)))))
                      (open-artist! (list-ref info 2) (list-ref info 3))))
                  (lambda (h _a _f)
                    `(text (font-size 14.0 weight 600 wrap none
                            color ,(lambda () (if (signal-get h) NUNE-MAGENTA NUNE-ORANGE)))
                           ,(lambda () (string-append (list-ref (signal-get active-album-sig) 3) " →")))))
               (text (font-size 11.0 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                     ,(lambda ()
                        (let ((ts (signal-get album-tracks-sig)))
                          (if (signal-get album-loading-sig)
                              "Loading tracks..."
                              (string-append (number->string (length ts)) " tracks"))))))
             ,(pressable
                (lambda (_)
                  (let ((ts (untrack (lambda () (signal-get album-tracks-sig)))))
                    (if (pair? ts) (play-from-list! ts 0))))
                (lambda (_h _a _f)
                  `(box (height 38 padding (0 20) align center justify center
                         bg ,NUNE-ORANGE bg2 ,NUNE-MAGENTA grad-dir 1
                         while-hover ((scale 1.03))
                         while-tap ((scale 0.95))
                         transition (,nune-spring-snappy))
                     (text (font-size 12.0 weight 700 wrap none color #xFFFFFFFF)
                           "▶ PLAY ALBUM")))))

           ;; Right: Numbered Album Tracklist
           (box (flex 1 direction column gap 10 clip #t)
             (box (height 18 flex-shrink 0 justify center)
               (text (font-size 11.0 weight 700 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                     "TRACKLIST"))
             ,(nune-scroll-box (lambda () (max 140.0 (- (body-h) 66.0))) 2
                (ui-for
                  (make-computed
                    (lambda ()
                      (let loop ((xs (signal-get album-tracks-sig)) (i 0) (acc '()))
                        (if (null? xs) (reverse acc)
                            (loop (cdr xs) (+ i 1) (cons (cons i (car xs)) acc))))))
                  (lambda (p) (ncm-track-id (cdr p)))
                  (lambda (pair-sig)
                    (let* ((p (untrack (lambda () (signal-get pair-sig))))
                           (idx (car p))
                           (tr (cdr p)))
                      (pressable
                        (lambda (_)
                          (play-from-list! (untrack (lambda () (signal-get album-tracks-sig))) (car (untrack (lambda () (signal-get pair-sig))))))
                        (lambda (h _a _f)
                          `(box (direction row align center justify space-between height 40 padding (0 12) gap 12
                                 while-hover ((translate-x 4.0))
                                 while-tap ((scale 0.99))
                                 transition (,nune-spring-snappy)
                                 bg ,(lambda ()
                                       (cond
                                         ((is-current-track? tr) (ncol dark-sig 'surface-hi))
                                         ((signal-get h) (ncol dark-sig 'hover))
                                         (else 0))))
                             (box (flex 1 direction row align center gap 14 clip #t)
                               (text (font-size 12.0 weight 700 wrap none
                                      color ,(lambda ()
                                               (if (is-current-track? tr) NUNE-MAGENTA (ncol dark-sig 'muted))))
                                     ,(lambda () (format-track-num (car (signal-get pair-sig)))))
                               (text (font-size 14.0
                                      weight ,(lambda () (if (is-current-track? tr) 700 400))
                                      wrap none
                                      color ,(lambda ()
                                               (if (is-current-track? tr) NUNE-MAGENTA (ncol dark-sig 'text))))
                                     ,(ncm-track-title tr)))
                             (text (font-size 12.0 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                                   ,(ncm-format-ms (ncm-track-duration-ms tr))))))))))))))

    ;; ---- View 5: now playing (Kinetic Stage + Spectrum + Synced LRC) --
    (define (build-now-playing-view)
      (let ((dir (untrack (lambda () (signal-get pivot-dir-sig)))))
        `(box (flex 1 direction row gap 40 padding (24 44 24 44) align center clip #t
               ,@(nune-enter (* 48.0 dir) 0.0 1.0 nune-metro-decel))
           ;; Left: Clickable Album Art (-> Album View) + Live 16-Band Spectrum
           (box (width 300 direction column gap 18
                 ,@(nune-enter 0.0 16.0 0.94 nune-spring-smooth))
             ,(pressable
                (lambda (_)
                  (let ((tr (untrack current-track)))
                    (open-album! (ncm-track-album-id tr) (ncm-track-album tr)
                                 (ncm-track-artist-id tr) (ncm-track-artist tr)
                                 (ncm-track-cover-url tr))))
                (lambda (_h _a _f)
                  `(box (width 300 height 300
                         shadow-color #x00000066 shadow-blur 24.0 shadow-oy 10.0
                         while-hover ((scale 1.02))
                         while-tap ((scale 0.98))
                         transition (,nune-spring-smooth))
                     ,(nune-cover-tile 300 cover-id-sig
                        (lambda () (ncm-track-title (current-track)))
                        (lambda () (ncm-track-artist (current-track)))
                        (untrack (lambda () (signal-get current-idx-sig)))))))
             (box (direction column gap 6)
               (text (font-size 10.0 weight 700 wrap none color ,(lambda () (ncol dark-sig 'muted)))
                     "LIVE SPECTRUM · PCM AUDIO")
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
                                   (col (if (< i 8) NUNE-ORANGE NUNE-MAGENTA)))
                              (painter-quad! p bx by bar-w bh col 0.0)
                              (loop (+ i 1))))))))))

           ;; Right: Giant Metro Typography + Clickable Artist/Album + Synced Lyrics
           (box (flex 1 direction column gap 16 clip #t)
             (box (direction column gap 8)
               (text (font-size 11.0 weight 700 wrap none color ,NUNE-ORANGE)
                     "NOW PLAYING · NUNE")
               (text (font-size 42.0 weight 300 wrap none
                      color ,(lambda () (ncol dark-sig 'text)))
                     ,(lambda () (ncm-track-title (current-track))))
               ;; Clickable Artist & Album deep-links right under the title!
               (box (direction row align center gap 10)
                 ,(pressable
                    (lambda (_)
                      (let ((tr (untrack current-track)))
                        (open-artist! (ncm-track-artist-id tr) (ncm-track-artist tr))))
                    (lambda (h _a _f)
                      `(box (padding (3 8)
                             bg ,(lambda () (if (signal-get h) (ncol dark-sig 'surface-hi) 0)))
                         (text (font-size 16.0 weight 600 wrap none
                                color ,(lambda () (if (signal-get h) NUNE-MAGENTA (ncol dark-sig 'text))))
                               ,(lambda () (string-append (ncm-track-artist (current-track)) " →"))))))
                 (text (font-size 16.0 wrap none color ,(lambda () (ncol dark-sig 'subtle))) "·")
                 ,(pressable
                    (lambda (_)
                      (let ((tr (untrack current-track)))
                        (open-album! (ncm-track-album-id tr) (ncm-track-album tr)
                                     (ncm-track-artist-id tr) (ncm-track-artist tr)
                                     (ncm-track-cover-url tr))))
                    (lambda (h _a _f)
                      `(box (padding (3 8)
                             bg ,(lambda () (if (signal-get h) (ncol dark-sig 'surface-hi) 0)))
                         (text (font-size 16.0 weight 500 wrap none
                                color ,(lambda () (if (signal-get h) NUNE-MAGENTA (ncol dark-sig 'muted))))
                               ,(lambda () (string-append (ncm-track-album (current-track)) " →"))))))))
             ;; Orangenta Divider Bar
             (box (width 160 height 3 bg ,NUNE-ORANGE bg2 ,NUNE-MAGENTA grad-dir 1))
             ;; Synced LRC Lyrics
             (box (direction column gap 10 padding (10 0))
               (text (font-size 10.0 weight 700 wrap none color ,(lambda () (ncol dark-sig 'muted)))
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
                    `(box (,@(nune-enter 0.0 10.0 1.0 nune-metro-decel))
                       (text (font-size ,(lambda () (if (cadr (signal-get row-sig)) 21.0 15.0))
                              weight ,(lambda () (if (cadr (signal-get row-sig)) 700 400))
                              wrap none
                              color ,(lambda ()
                                       (if (cadr (signal-get row-sig))
                                           NUNE-MAGENTA
                                           (ncol dark-sig 'muted))))
                             ,(lambda () (list-ref (signal-get row-sig) 2)))))))))))

    ;; ---- Persistent Bottom Transport Bar ------------------------------
    (define (build-transport-bar)
      `(box (height 78 flex-shrink 0 direction column
             bg ,(lambda () (ncol dark-sig 'bar-bg))
             border-width 1.0 border-color ,(lambda () (ncol dark-sig 'border)))
         ;; Full-width Orangenta Interactive Scrub Bar (paint-only canvas: zero layout churn at 20Hz)
         ,(let ((scrub-dragging #f))
            (define (seek-from-x x)
              (let* ((ws (untrack (lambda () (signal-get window-size-signal))))
                     (win-w (let ((w (vector-ref ws 0))) (if (> w 0.0) w 1120.0)))
                     (ratio (max 0.0 (min 1.0 (/ x win-w))))
                     (dur (untrack (lambda () (signal-get dur-sec-sig))))
                     (target (* ratio dur)))
                (signal-set! pos-sec-sig target)
                (signal-set! pos-sec-int-sig (exact (floor target)))
                (if (> audio-handle 0) (ui-audio-seek audio-handle target))))
            (canvas -1.0 6.0
              (lambda (p cw _ch)
                (let* ((w (if (> cw 0.0) cw 1180.0))
                       (dur (max 1.0 (signal-get dur-sec-sig)))
                       (pos (signal-get pos-sec-sig))
                       (fill-w (* w (max 0.0 (min 1.0 (/ pos dur))))))
                  (painter-quad! p 0.0 0.0 w 4.0 (ncol dark-sig 'surface-hi) 0.0)
                  (if (> fill-w 0.5)
                      (painter-quad! p 0.0 0.0 fill-w 4.0 NUNE-MAGENTA 0.0))))
              'cursor 'pointer
              'on-pointer-down (lambda (x _y _btn)
                                 (set! scrub-dragging #t)
                                 (seek-from-x x))
              'on-pointer-move (lambda (x _y)
                                 (if scrub-dragging (seek-from-x x)))
              'on-pointer-up (lambda (_x _y _btn)
                               (set! scrub-dragging #f))))

         ;; Main Transport Row
         (box (flex 1 direction row align center justify space-between padding (0 28))
           ;; Track Info (clickable -> now playing / artist) + Heart
           (box (width 320 direction row align center gap 12)
             ,(pressable (lambda (_) (switch-view! 'nowplaying))
                (lambda (_h _a _f)
                  `(box (width 42 height 42 flex-shrink 0 clip #t
                         while-hover ((scale 1.06))
                         while-tap ((scale 0.94))
                         transition (,nune-spring-snappy))
                     ,(canvas 42 42
                        (lambda (p w h)
                          (let ((cid (signal-get cover-id-sig))
                                (pl (signal-get playing-sig))
                                (sp (signal-get spectrum-sig)))
                            (if (> cid 0)
                                (begin
                                  (painter-image! p cid 0.0 0.0 w h)
                                  (if pl (painter-quad! p 0.0 0.0 w h #x00000055 0.0)))
                                (painter-quad! p 0.0 0.0 w h NUNE-MAGENTA 0.0))
                            (if (or (<= cid 0) pl)
                                (let ((b0 (if pl (max 4.0 (* 16.0 (vector-ref sp 1))) 7.0))
                                      (b1 (if pl (max 5.0 (* 17.0 (vector-ref sp 5))) 13.0))
                                      (b2 (if pl (max 4.0 (* 16.0 (vector-ref sp 10))) 9.0)))
                                  (painter-quad! p 13.0 (- 30.0 b0) 3.0 b0 #xFFFFFFFF 0.0)
                                  (painter-quad! p 19.0 (- 30.0 b1) 3.0 b1 #xFFFFFFFF 0.0)
                                  (painter-quad! p 25.0 (- 30.0 b2) 3.0 b2 #xFFFFFFFF 0.0)))))))))
             (box (flex 1 direction column gap 2 clip #t)
               ,(pressable (lambda (_) (switch-view! 'nowplaying))
                  (lambda (h _a _f)
                    `(text (font-size 14.0 weight 600 wrap none
                            color ,(lambda () (if (signal-get h) NUNE-MAGENTA (ncol dark-sig 'text))))
                           ,(lambda () (ncm-track-title (current-track))))))
               ,(pressable
                  (lambda (_)
                    (let ((tr (untrack current-track)))
                      (open-artist! (ncm-track-artist-id tr) (ncm-track-artist tr))))
                  (lambda (h _a _f)
                    `(text (font-size 11.0 wrap none
                            color ,(lambda () (if (signal-get h) NUNE-MAGENTA (ncol dark-sig 'muted))))
                           ,(lambda () (ncm-track-artist (current-track)))))))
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
                (lambda (_h _a _f)
                  `(box (width 28 height 28 align center justify center
                         while-hover ((scale 1.15))
                         while-tap ((scale 0.85))
                         transition (,nune-spring-snappy))
                     (text (font-size 16.0 weight 700 wrap none
                            color ,(lambda ()
                                     (if (memv (ncm-track-id (current-track)) (signal-get liked-ids-sig))
                                         NUNE-MAGENTA
                                         (ncol dark-sig 'muted))))
                           ,(lambda ()
                              (if (memv (ncm-track-id (current-track)) (signal-get liked-ids-sig))
                                  "♥" "♡")))))))

           ;; Center Playback Controls
           (box (direction row align center gap 18)
             ,(pressable (lambda (_) (signal-update! shuffle-sig not))
                (lambda (_h _a _f)
                  `(text (font-size 11.0 weight 700 wrap none
                          color ,(lambda () (if (signal-get shuffle-sig) NUNE-MAGENTA (ncol dark-sig 'muted))))
                         "SHUF")))
             ,(pressable (lambda (_) (prev-track!))
                (lambda (h _a _f)
                  `(box (width 32 height 32 radius 16.0 align center justify center
                         bg ,(lambda () (if (signal-get h) (ncol dark-sig 'hover) 0))
                         while-hover ((scale 1.08))
                         while-tap ((scale 0.90))
                         transition (,nune-spring-snappy))
                     ,(ui-icon 0 16 (lambda () (ncol dark-sig 'text))))))
             ,(pressable (lambda (_) (toggle-play!))
                (lambda (h _a _f)
                  `(box (width 44 height 44 radius 22.0 align center justify center
                         bg ,(lambda () (if (signal-get h) NUNE-MAGENTA 0))
                         border-width 2.0
                         border-color ,(lambda () (if (signal-get playing-sig) NUNE-MAGENTA (ncol dark-sig 'text)))
                         while-hover ((scale 1.07))
                         while-tap ((scale 0.90))
                         transition (,nune-spring-snappy))
                     ,(canvas 18 18
                        (lambda (p _w _h)
                          (let ((col (if (signal-get h) #xFFFFFFFF (ncol dark-sig 'text))))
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
                         bg ,(lambda () (if (signal-get h) (ncol dark-sig 'hover) 0))
                         while-hover ((scale 1.08))
                         while-tap ((scale 0.90))
                         transition (,nune-spring-snappy))
                     ,(ui-icon 1 16 (lambda () (ncol dark-sig 'text))))))
             ,(pressable
                (lambda (_)
                  (let ((r (untrack (lambda () (signal-get repeat-sig)))))
                    (signal-set! repeat-sig
                      (cond ((eq? r 'off) 'all) ((eq? r 'all) 'one) (else 'off)))))
                (lambda (_h _a _f)
                  `(text (font-size 11.0 weight 700 wrap none
                          color ,(lambda () (if (eq? (signal-get repeat-sig) 'off)
                                                (ncol dark-sig 'muted)
                                                NUNE-ORANGE)))
                         ,(lambda ()
                            (let ((r (signal-get repeat-sig)))
                              (cond ((eq? r 'one) "REP 1")
                                    ((eq? r 'all) "REP")
                                    (else "REP"))))))))

           ;; Right: Timecode + Mute Toggle + Draggable Volume Slider
           (box (width 268 direction row align center justify end gap 10)
             (box (width 82 flex-shrink 0 direction row justify end clip #t)
               (text (font-size 12.0 weight 500 wrap none
                      color ,(lambda () (ncol dark-sig 'muted)))
                     ,(lambda ()
                        (string-append (format-sec (inexact (signal-get pos-sec-int-sig)))
                                       " / "
                                       (format-sec (signal-get dur-sec-sig))))))
             ,(let ((last-vol 0.85))
                (pressable
                  (lambda (_)
                    (let ((v (untrack (lambda () (signal-get vol-sig)))))
                      (let ((nv (if (> v 0.01)
                                    (begin (set! last-vol v) 0.0)
                                    (if (> last-vol 0.05) last-vol 0.85))))
                        (signal-set! vol-sig nv)
                        (if (> audio-handle 0) (ui-audio-set-volume audio-handle nv)))))
                  (lambda (h _a _f)
                    `(box (padding (4 2) align center justify center)
                       (text (font-size 10.0 weight 700 wrap none
                              color ,(lambda ()
                                       (cond
                                         ((<= (signal-get vol-sig) 0.01) NUNE-ORANGE)
                                         ((signal-get h) NUNE-MAGENTA)
                                         (else (ncol dark-sig 'muted)))))
                             ,(lambda ()
                                (if (<= (signal-get vol-sig) 0.01) "MUTE" "VOL")))))))
             ,(let ((vol-w 92.0)
                    (vol-dragging #f)
                    (vol-drag-sig (make-signal #f)))
                (define (apply-vol! nv)
                  (let ((clamped (max 0.0 (min 1.0 nv))))
                    (signal-set! vol-sig clamped)
                    (if (> audio-handle 0) (ui-audio-set-volume audio-handle clamped))))
                (define (update-vol-from-x x)
                  (let* ((pad 7.0)
                         (track-w (max 1.0 (- vol-w (* 2.0 pad))))
                         (f (max 0.0 (min 1.0 (/ (- x pad) track-w)))))
                    (apply-vol! f)))
                (canvas vol-w 24.0
                  (lambda (p cw ch)
                    (let* ((v (max 0.0 (min 1.0 (signal-get vol-sig))))
                           (drag? (signal-get vol-drag-sig))
                           (pad 7.0)
                           (track-w (max 1.0 (- cw (* 2.0 pad))))
                           (cy (* ch 0.5))
                           (hx (+ pad (* v track-w)))
                           (fill-w (max 0.0 (- hx pad))))
                      (painter-quad! p pad (- cy 2.0) track-w 4.0
                                     (ncol dark-sig 'surface-hi) 2.0)
                      (if (> fill-w 0.5)
                          (painter-quad! p pad (- cy 2.0) fill-w 4.0
                                         (if drag? NUNE-MAGENTA NUNE-ORANGE) 2.0))
                      (painter-circle! p hx cy (if drag? 7.0 5.5) NUNE-MAGENTA)
                      (painter-circle! p hx cy (if drag? 3.0 2.0) #xFFFFFFFF)))
                  'cursor 'pointer
                  'on-pointer-down (lambda (x _y _btn)
                                     (set! vol-dragging #t)
                                     (signal-set! vol-drag-sig #t)
                                     (update-vol-from-x x))
                  'on-pointer-move (lambda (x _y)
                                     (if vol-dragging (update-vol-from-x x)))
                  'on-pointer-up (lambda (_x _y _btn)
                                   (set! vol-dragging #f)
                                   (signal-set! vol-drag-sig #f))
                  'on-wheel (lambda (_x _y _dx dy)
                              (let ((cur (untrack (lambda () (signal-get vol-sig)))))
                                (apply-vol! (+ cur (if (> dy 0.0) 0.05 -0.05)))))))))))

    ;; ---- Root Nune Shell ----------------------------------------------
    (if live-fetch?
        (begin
          (load-chart! ncm-chart-hot "热歌榜 · HOT 50")
          (ui-spawn-async
            (lambda ()
              (let loop ()
                (virtual-thread-sleep! 0.05)
                (if (> audio-handle 0)
                    (ui-enqueue-main!
                      (lambda ()
                        (if (and (> audio-handle 0)
                             (= (ui-audio-status audio-handle status-bv) 0))
                        (let ((pl (= (bv-ref-i32-le status-bv 0) 1))
                              (ended (= (bv-ref-i32-le status-bv 4) 1))
                              (pos (bv-ref-f32-le status-bv 8))
                              (dur (bv-ref-f32-le status-bv 12))
                              (spec (make-vector 16 0.0)))
                          (let sloop ((i 0))
                            (if (< i 16)
                                (begin
                                  (vector-set! spec i (bv-ref-f32-le status-bv (+ 20 (* i 4))))
                                  (sloop (+ i 1)))))
                          (batch
                            (lambda ()
                              (signal-set! playing-sig pl)
                              (signal-set! pos-sec-sig pos)
                              (let ((pi (exact (floor (max 0.0 pos)))))
                                (if (not (= pi (untrack (lambda () (signal-get pos-sec-int-sig)))))
                                    (signal-set! pos-sec-int-sig pi)))
                              (if (> dur 1.0) (signal-set! dur-sec-sig dur))
                              (signal-set! spectrum-sig spec)))
                          (if ended
                              (let ((rep (untrack (lambda () (signal-get repeat-sig)))))
                                (cond
                                  ((eq? rep 'one)
                                   (play-from-list! (untrack (lambda () (signal-get queue-sig)))
                                                    (untrack (lambda () (signal-get current-idx-sig)))))
                                  ((eq? rep 'all) (next-track!))))))))))
                (loop)))
            #f)))

    `(box (width ,(lambda () (vector-ref (signal-get window-size-signal) 0))
           height ,(lambda () (vector-ref (signal-get window-size-signal) 1))
           direction column bg ,(lambda () (ncol dark-sig 'bg)))
       ;; Top Nune Header: Wordmark + Lowercase Panorama Pivot + Theme Toggle
       (box (height 72 flex-shrink 0 direction row align center justify space-between padding (14 32 8 32) clip #t)
         (box (direction row align center gap 28)
           ;; Nune Gem Accent + Wordmark
           (box (direction row align center gap 8)
             (box (width 10 height 28 bg ,NUNE-ORANGE bg2 ,NUNE-MAGENTA grad-dir 0))
             (text (font-size 20.0 weight 700 wrap none
                    color ,(lambda () (ncol dark-sig 'text)))
                   "nune"))
           ;; Pivot Navigation
           (box (direction row align center gap 22)
             ,(nune-pivot-item 'quickplay "quickplay")
             ,(nune-pivot-item 'collection "collection")
             ,(nune-pivot-item 'nowplaying "now playing")))
         ;; Right: Light/Dark Canvas Switch
         ,(pressable (lambda (_) (signal-update! dark-sig not))
            (lambda (h _a _f)
              `(box (height 28 padding (0 12) align center justify center
                     bg ,(lambda () (if (signal-get h) (ncol dark-sig 'hover) (ncol dark-sig 'surface)))
                     border-width 1.0 border-color ,(lambda () (ncol dark-sig 'border))
                     while-hover ((scale 1.03))
                     while-tap ((scale 0.96))
                     transition (,nune-spring-snappy))
                 (text (font-size 11.0 weight 700 wrap none
                        color ,(lambda () (ncol dark-sig 'text)))
                       ,(lambda () (if (signal-get dark-sig) "LIGHT CANVAS" "DARK CANVAS")))))))

       ;; Active Pivot Body (exact height = window - header(72) - transport(78))
       (box (height ,body-h flex-shrink 0
             direction column clip #t)
         ,(ui-show (make-computed (lambda () (eq? (signal-get view-sig) 'quickplay)))
            build-quickplay-view)
         ,(ui-show (make-computed (lambda () (eq? (signal-get view-sig) 'collection)))
            build-collection-view)
         ,(ui-show (make-computed (lambda () (eq? (signal-get view-sig) 'artist)))
            build-artist-view)
         ,(ui-show (make-computed (lambda () (eq? (signal-get view-sig) 'album)))
            build-album-view)
         ,(ui-show (make-computed (lambda () (eq? (signal-get view-sig) 'nowplaying)))
            build-now-playing-view))

       ;; Persistent Bottom Transport Bar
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
                     ((string=? v "artist") 'artist)
                     ((string=? v "album") 'album)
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
                       (build-nune-player view dark? #f)))))
        (write-headless-png png-path w h rgba)
        (display "Wrote Nune player headless PNG to ")
        (display png-path) (newline))
      (ui-run "Nune" 1180 720
              (lambda () (build-nune-player view dark? #t)))))
