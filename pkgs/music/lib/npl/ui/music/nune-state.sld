; (npl ui music nune-state) — Nune Music Player State, Audio Engine & Cover LRU Cache.
(define-library (npl ui music nune-state)
  (export format-sec format-track-num
          extract-albums extract-artists chunk-rows index-tracks
          make-nune-app nune-app?
          nune-app-dark-sig nune-app-view-sig nune-app-prev-view-sig
          nune-app-col-tab-sig nune-app-tracks-sig nune-app-chart-name-sig
          nune-app-selected-artist nune-app-queue-sig nune-app-queue-name-sig
          nune-app-queue-open-sig nune-app-eq-open-sig nune-app-eq-gains-sig
          nune-app-viz-mode-sig nune-app-add-pl-track-sig
          nune-app-user-playlists-sig nune-app-sub-artists-sig nune-app-sub-albums-sig
          nune-app-daily-tracks-sig nune-app-fm-mode-sig nune-app-similar-tracks-sig
          nune-app-search-tracks-sig nune-app-search-query-sig nune-app-search-loading-sig
          nune-app-tracks-limit-sig
          nune-app-current-idx-sig
          nune-app-current-track-sig nune-app-active-artist-sig
          nune-app-artist-tracks-sig nune-app-artist-loading-sig
          nune-app-active-album-sig nune-app-album-tracks-sig
          nune-app-album-loading-sig nune-app-playing-sig
          nune-app-pos-sec-sig nune-app-pos-sec-int-sig nune-app-dur-sec-sig
          nune-app-vol-sig nune-app-shuffle-sig nune-app-repeat-sig
          nune-app-liked-ids-sig nune-app-status-sig nune-app-lyrics-sig
          nune-app-spectrum-sig nune-app-search-buf nune-app-pivot-dir-sig
          nune-app-cover-id-sig nune-app-album-cover-sig nune-app-live-fetch?
          nune-app-audio-handle
          nune-body-h nune-current-track nune-is-current-track? nune-track-liked?
          nune-get-cover-sig nune-switch-view! nune-stop-audio!
          nune-play-from-list! nune-play-track-at! nune-toggle-play!
          nune-next-track! nune-prev-track! nune-seek! nune-set-volume!
          nune-set-eq-band! nune-set-eq-vec! nune-cycle-viz!
          nune-remove-from-queue! nune-save-state! nune-restore-playback!
          nune-toggle-like! nune-cycle-repeat!
          nune-open-artist! nune-open-album! nune-open-playlist!
          nune-add-track-to-playlist! nune-sync-user-library! nune-reset-user-library!
          nune-load-daily-rec! nune-start-personal-fm!
          nune-load-chart! nune-load-more-tracks!
          nune-run-search! nune-load-more-search! nune-start-poller!)
  (import (scheme base)
          (scheme inexact)
          (npl ui)
          (npl ui native)
          (npl ui media)
          (npl ui signal)
          (npl ui async)
          (npl ui text-edit)
          (npl ui ds nune)
          (npl ui music netease)
          (npl ui music nune-cache)
          (npl ui music nune-viz)
          (npl ui music nune-persist)
          (npl thread virtual))
  (begin
    ;; ---- Pure Data & Formatting Helpers -------------------------------
    (define (format-sec sec)
      (ncm-format-ms (* (max 0.0 sec) 1000.0)))

    (define (format-track-num idx)
      (let ((n (+ idx 1)))
        (if (< n 10)
            (string-append "0" (number->string n))
            (number->string n))))

    ;; Extract deduplicated albums: (list album-id album-name artist-id artist-name cover-url count)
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

    ;; Extract deduplicated artists: (list artist-id artist-name first-album count cover-url)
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

    (define (chunk-rows lst cols)
      (let loop ((xs lst) (cur '()) (k 0) (acc '()))
        (cond
          ((null? xs)
           (reverse (if (null? cur) acc (cons (reverse cur) acc))))
          ((= k cols)
           (loop xs '() 0 (cons (reverse cur) acc)))
          (else
           (loop (cdr xs) (cons (car xs) cur) (+ k 1) acc)))))

    (define (index-tracks tracks limit)
      (let loop ((xs tracks) (i 0) (acc '()))
        (if (or (null? xs) (and limit (>= i limit)))
            (reverse acc)
            (loop (cdr xs) (+ i 1) (cons (cons i (car xs)) acc)))))

    ;; ---- Nune Application State Record --------------------------------
    (define-record-type <nune-app>
      (%make-nune-app
        dark-sig view-sig prev-view-sig col-tab-sig
        tracks-sig chart-name-sig selected-artist
        queue-sig queue-name-sig queue-open-sig
        eq-open-sig eq-gains-sig viz-mode-sig add-pl-track-sig
        user-playlists-sig sub-artists-sig sub-albums-sig
        daily-tracks-sig fm-mode-sig similar-tracks-sig
        search-tracks-sig search-query-sig search-offset-sig search-loading-sig
        tracks-limit-sig
        current-idx-sig current-track-sig
        active-artist-sig artist-tracks-sig artist-loading-sig
        active-album-sig album-tracks-sig album-loading-sig
        playing-sig pos-sec-sig pos-sec-int-sig dur-sec-sig
        vol-sig shuffle-sig repeat-sig liked-ids-sig
        status-sig lyrics-sig spectrum-sig search-buf
        pivot-dir-sig live-fetch?
        audio-handle play-seq artist-seq album-seq status-bv
        cover-cache empty-cover-sig cover-id-sig album-cover-sig)
      nune-app?
      (dark-sig           nune-app-dark-sig)
      (view-sig           nune-app-view-sig)
      (prev-view-sig      nune-app-prev-view-sig)
      (col-tab-sig        nune-app-col-tab-sig)
      (tracks-sig         nune-app-tracks-sig)
      (chart-name-sig     nune-app-chart-name-sig)
      (selected-artist    nune-app-selected-artist)
      (queue-sig          nune-app-queue-sig)
      (queue-name-sig     nune-app-queue-name-sig)
      (queue-open-sig     nune-app-queue-open-sig)
      (eq-open-sig        nune-app-eq-open-sig)
      (eq-gains-sig       nune-app-eq-gains-sig)
      (viz-mode-sig       nune-app-viz-mode-sig)
      (add-pl-track-sig   nune-app-add-pl-track-sig)
      (user-playlists-sig nune-app-user-playlists-sig)
      (sub-artists-sig    nune-app-sub-artists-sig)
      (sub-albums-sig     nune-app-sub-albums-sig)
      (daily-tracks-sig   nune-app-daily-tracks-sig)
      (fm-mode-sig        nune-app-fm-mode-sig)
      (similar-tracks-sig nune-app-similar-tracks-sig)
      (search-tracks-sig  nune-app-search-tracks-sig)
      (search-query-sig   nune-app-search-query-sig)
      (search-offset-sig  nune-app-search-offset-sig)
      (search-loading-sig nune-app-search-loading-sig)
      (tracks-limit-sig   nune-app-tracks-limit-sig)
      (current-idx-sig    nune-app-current-idx-sig)
      (current-track-sig  nune-app-current-track-sig)
      (active-artist-sig  nune-app-active-artist-sig)
      (artist-tracks-sig  nune-app-artist-tracks-sig)
      (artist-loading-sig nune-app-artist-loading-sig)
      (active-album-sig   nune-app-active-album-sig)
      (album-tracks-sig   nune-app-album-tracks-sig)
      (album-loading-sig  nune-app-album-loading-sig)
      (playing-sig        nune-app-playing-sig)
      (pos-sec-sig        nune-app-pos-sec-sig)
      (pos-sec-int-sig    nune-app-pos-sec-int-sig)
      (dur-sec-sig        nune-app-dur-sec-sig)
      (vol-sig            nune-app-vol-sig)
      (shuffle-sig        nune-app-shuffle-sig)
      (repeat-sig         nune-app-repeat-sig)
      (liked-ids-sig      nune-app-liked-ids-sig)
      (status-sig         nune-app-status-sig)
      (lyrics-sig         nune-app-lyrics-sig)
      (spectrum-sig       nune-app-spectrum-sig)
      (search-buf         nune-app-search-buf)
      (pivot-dir-sig      nune-app-pivot-dir-sig)
      (live-fetch?        nune-app-live-fetch?)
      (audio-handle       nune-app-audio-handle nune-app-audio-handle-set!)
      (play-seq           nune-app-play-seq nune-app-play-seq-set!)
      (artist-seq         nune-app-artist-seq nune-app-artist-seq-set!)
      (album-seq          nune-app-album-seq nune-app-album-seq-set!)
      (status-bv          nune-app-status-bv)
      (cover-cache        nune-app-cover-cache nune-app-cover-cache-set!)
      (empty-cover-sig    nune-app-empty-cover-sig)
      (cover-id-sig       nune-app-cover-id-sig nune-app-cover-id-sig-set!)
      (album-cover-sig    nune-app-album-cover-sig nune-app-album-cover-sig-set!))

    (define COVER-CACHE-MAX 80)
    (define user-sync-seq 0)
    (define cover-job-queue '())
    (define cover-workers-active 0)
    (define COVER-MAX-WORKERS 2)

    (define (pump-cover-workers! app)
      (let loop ()
        (if (and (< cover-workers-active COVER-MAX-WORKERS)
                 (pair? cover-job-queue))
            (let ((job (car cover-job-queue)))
              (set! cover-job-queue (cdr cover-job-queue))
              (set! cover-workers-active (+ cover-workers-active 1))
              (ui-spawn-async
                (lambda ()
                  (let* ((url (car job))
                         (sig (cdr job))
                         (bytes (nune-cache-cover-bytes url 140 ncm-fetch-cover-bytes))
                         (cid (if bytes (ui-media-decode-image bytes 140 140) -1)))
                    (ui-enqueue-main!
                      (lambda ()
                        (set! cover-workers-active (max 0 (- cover-workers-active 1)))
                        (if (> cid 0)
                            (if (assoc url (nune-app-cover-cache app))
                                (signal-set! sig cid)
                                (ui-image-destroy cid)))
                        (pump-cover-workers! app)))))
                #f)
              (loop)))))

    (define (make-nune-app initial-view initial-dark? live-fetch?)
      (let* ((init-tracks (ncm-demo-tracks))
             (app (%make-nune-app
                    (make-signal initial-dark?)
                    (make-signal initial-view)
                    (make-signal 'collection)
                    (make-signal 'overview)
                    (make-signal init-tracks)
                    (make-signal "热歌榜 · HOT 50")
                    (make-signal "ALL ARTISTS")
                    (make-signal init-tracks)
                    (make-signal "热歌榜 · HOT 50")
                    (make-signal #f)
                    (make-signal #f)
                    (make-signal #(0.0 0.0 0.0 0.0 0.0))
                    (make-signal 'bars)
                    (make-signal #f)
                    (make-signal '())
                    (make-signal '())
                    (make-signal '())
                    (make-signal '())
                    (make-signal #f)
                    (make-signal '())
                    (make-signal '())
                    (make-signal "")
                    (make-signal 0)
                    (make-signal #f)
                    (make-signal 20)
                    (make-signal 0)
                    (make-signal (car init-tracks))
                    (make-signal (list 0 "周杰伦"))
                    (make-signal init-tracks)
                    (make-signal #f)
                    (make-signal (list 0 "叶惠美" 0 "周杰伦" ""))
                    (make-signal init-tracks)
                    (make-signal #f)
                    (make-signal #f)
                    (make-signal 48.0)
                    (make-signal 48)
                    (make-signal 269.0)
                    (make-signal 0.85)
                    (make-signal #f)
                    (make-signal 'all)
                    (make-signal '(186016 65766))
                    (make-signal (if (ui-media-available?)
                                     "Audio Ready · Nune"
                                     "Preview Mode (Audio engine unavailable)"))
                    (make-signal
                      '((0.0  . "故事的小黄花 从出生那年就飘着")
                        (18.0 . "童年的荡秋千 随记忆一直晃到现在")
                        (34.0 . "Re So So Si Do Si La So La Si Si Si Si La Si La So")
                        (47.0 . "吹着前奏望着天空 我想起花瓣试着掉落")
                        (62.0 . "为你翘课的那一天 花落的那一天")
                        (76.0 . "教室的那一间 我怎么看不见")
                        (90.0 . "消失的下雨天 我好想再淋一遍")))
                    (make-signal (vector 0.25 0.45 0.72 0.85 0.62 0.78 0.90 0.55
                                         0.68 0.82 0.60 0.48 0.74 0.52 0.35 0.22))
                    (make-text-buffer "" #f)
                    (make-signal 1.0)
                    live-fetch?
                    -1 0 0 0 (make-bytevector 92 0)
                    '() (make-signal -1) #f #f)))
        (nune-app-cover-id-sig-set! app
          (make-computed
            (lambda ()
              (signal-get (nune-get-cover-sig app
                            (ncm-track-cover-url (signal-get (nune-app-current-track-sig app))))))))
        (nune-app-album-cover-sig-set! app
          (make-computed
            (lambda ()
              (signal-get (nune-get-cover-sig app
                            (list-ref (signal-get (nune-app-active-album-sig app)) 4))))))
        app))

    ;; ---- Shared Reactive Cover-Art LRU Cache (260px, max 128) ---------
    (define (cover-cache-touch! app url)
      (let loop ((xs (nune-app-cover-cache app)) (prev '()))
        (cond
          ((null? xs) #f)
          ((string=? (caar xs) url)
           (let ((entry (car xs)))
             (nune-app-cover-cache-set! app (cons entry (append (reverse prev) (cdr xs))))
             entry))
          (else (loop (cdr xs) (cons (car xs) prev))))))

    (define (cover-cache-evict-if-needed! app)
      (let ((cache (nune-app-cover-cache app)))
        (if (> (length cache) COVER-CACHE-MAX)
            (let* ((keep-u1 (ncm-track-cover-url
                              (untrack (lambda () (signal-get (nune-app-current-track-sig app))))))
                   (keep-u2 (list-ref
                              (untrack (lambda () (signal-get (nune-app-active-album-sig app)))) 4))
                   (rev (reverse cache)))
              (let loop ((xs rev) (kept '()) (evicted? #f))
                (cond
                  ((null? xs)
                   (nune-app-cover-cache-set! app kept))
                  ((and (not evicted?)
                        (not (string=? (caar xs) keep-u1))
                        (not (string=? (caar xs) keep-u2)))
                   (let ((cid (untrack (lambda () (signal-get (cdar xs))))))
                     (if (> cid 0) (ui-image-destroy cid)))
                   (loop (cdr xs) kept #t))
                  (else
                   (loop (cdr xs) (cons (car xs) kept) evicted?))))))))

    (define (nune-get-cover-sig app url)
      (if (or (not (string? url)) (= (string-length url) 0))
          (nune-app-empty-cover-sig app)
          (let ((hit (cover-cache-touch! app url)))
            (if hit
                (cdr hit)
                (let ((sig (make-signal -1)))
                  (nune-app-cover-cache-set! app (cons (cons url sig) (nune-app-cover-cache app)))
                  (cover-cache-evict-if-needed! app)
                  (if (and (nune-app-live-fetch? app) (ui-media-available?))
                      (begin
                        (set! cover-job-queue (append cover-job-queue (list (cons url sig))))
                        (pump-cover-workers! app)))
                  sig)))))

    ;; ---- Navigation & Playback Engine ---------------------------------
    (define (nune-body-h)
      (max 240.0 (- (vector-ref (signal-get window-size-signal) 1) 150.0)))

    (define (nune-current-track app)
      (signal-get (nune-app-current-track-sig app)))

    (define (nune-is-current-track? app tr)
      (= (ncm-track-id tr) (ncm-track-id (nune-current-track app))))

    (define (nune-track-liked? app track-id)
      (and (memv track-id (signal-get (nune-app-liked-ids-sig app))) #t))

    (define (pivot-rank sym)
      (cond ((eq? sym 'quickplay) 0)
            ((eq? sym 'collection) 1)
            ((eq? sym 'search) 2)
            ((eq? sym 'artist) 3)
            ((eq? sym 'album) 4)
            (else 5)))

    (define (nune-switch-view! app next-sym)
      (let ((cur (untrack (lambda () (signal-get (nune-app-view-sig app))))))
        (if (not (eq? cur next-sym))
            (begin
              (if (memq cur '(quickplay collection search nowplaying))
                  (signal-set! (nune-app-prev-view-sig app) cur))
              (signal-set! (nune-app-pivot-dir-sig app)
                (nune-pivot-dir (pivot-rank cur) (pivot-rank next-sym)))
              (signal-set! (nune-app-view-sig app) next-sym)))))

    (define (apply-eq-to-handle! app h)
      (if (> h 0)
          (let ((g (untrack (lambda () (signal-get (nune-app-eq-gains-sig app))))))
            (ui-audio-set-eq h (vector-ref g 0) (vector-ref g 1)
                             (vector-ref g 2) (vector-ref g 3) (vector-ref g 4)))))

    (define (nune-save-state! app)
      (if (nune-app-live-fetch? app)
          (nune-save-playback!
            (untrack (lambda () (signal-get (nune-app-queue-sig app))))
            (untrack (lambda () (signal-get (nune-app-queue-name-sig app))))
            (untrack (lambda () (signal-get (nune-app-current-idx-sig app))))
            (untrack (lambda () (signal-get (nune-app-pos-sec-sig app))))
            (untrack (lambda () (signal-get (nune-app-vol-sig app))))
            (untrack (lambda () (signal-get (nune-app-shuffle-sig app))))
            (untrack (lambda () (signal-get (nune-app-repeat-sig app))))
            (untrack (lambda () (signal-get (nune-app-eq-gains-sig app))))
            (untrack (lambda () (signal-get (nune-app-viz-mode-sig app))))
            (untrack (lambda () (signal-get (nune-app-dark-sig app)))))))

    (define (nune-restore-playback! app)
      (let ((saved (nune-load-playback)))
        (if saved
            (let* ((q (cdr (assq 'queue saved)))
                   (qn (cdr (assq 'queue-name saved)))
                   (idx (max 0 (min (- (length q) 1) (cdr (assq 'idx saved)))))
                   (pos (cdr (assq 'pos-sec saved)))
                   (vol (cdr (assq 'vol saved)))
                   (shuf (cdr (assq 'shuffle saved)))
                   (rep (cdr (assq 'repeat saved)))
                   (eqv (cdr (assq 'eq saved)))
                   (viz (cdr (assq 'viz saved)))
                   (dk (cdr (assq 'dark saved)))
                   (tr (list-ref q idx)))
              (batch
                (lambda ()
                  (signal-set! (nune-app-queue-sig app) q)
                  (if (string? qn) (signal-set! (nune-app-queue-name-sig app) qn))
                  (signal-set! (nune-app-current-idx-sig app) idx)
                  (signal-set! (nune-app-current-track-sig app) tr)
                  (if (number? pos)
                      (begin
                        (signal-set! (nune-app-pos-sec-sig app) pos)
                        (signal-set! (nune-app-pos-sec-int-sig app) (exact (floor (max 0.0 pos))))))
                  (signal-set! (nune-app-dur-sec-sig app)
                    (/ (inexact (max 1000 (ncm-track-duration-ms tr))) 1000.0))
                  (if (number? vol) (signal-set! (nune-app-vol-sig app) vol))
                  (signal-set! (nune-app-shuffle-sig app) (and shuf #t))
                  (if (memq rep '(off all one)) (signal-set! (nune-app-repeat-sig app) rep))
                  (if (and (vector? eqv) (= (vector-length eqv) 5))
                      (signal-set! (nune-app-eq-gains-sig app) eqv))
                  (if (memq viz '(bars mirror curve pulse))
                      (signal-set! (nune-app-viz-mode-sig app) viz))
                  (signal-set! (nune-app-dark-sig app) (and dk #t))))))))

    (define (nune-stop-audio! app)
      (let ((h (nune-app-audio-handle app)))
        (if (> h 0)
            (begin
              (nune-app-audio-handle-set! app -1)
              (ui-audio-close h))))
      (signal-set! (nune-app-playing-sig app) #f))

    (define (nune-play-from-list! app track-list idx . opt-name)
      (let ((n (length track-list)))
        (if (> n 0)
            (let* ((safe-idx (modulo idx n))
                   (tr (list-ref track-list safe-idx))
                   (tid (ncm-track-id tr))
                   (cur-qn (untrack (lambda () (signal-get (nune-app-queue-name-sig app)))))
                   (qname (if (pair? opt-name) (car opt-name)
                              (if (and (string? cur-qn) (> (string-length cur-qn) 0))
                                  cur-qn
                                  (untrack (lambda () (signal-get (nune-app-chart-name-sig app))))))))
              (nune-app-play-seq-set! app (+ (nune-app-play-seq app) 1))
              (let ((my-seq (nune-app-play-seq app)))
                (nune-stop-audio! app)
                (batch
                  (lambda ()
                    (signal-set! (nune-app-queue-sig app) track-list)
                    (if (string? qname) (signal-set! (nune-app-queue-name-sig app) qname))
                    (signal-set! (nune-app-current-idx-sig app) safe-idx)
                    (signal-set! (nune-app-current-track-sig app) tr)
                    (signal-set! (nune-app-pos-sec-sig app) 0.0)
                    (signal-set! (nune-app-pos-sec-int-sig app) 0)
                    (signal-set! (nune-app-dur-sec-sig app)
                      (/ (inexact (max 1000 (ncm-track-duration-ms tr))) 1000.0))
                    (signal-set! (nune-app-status-sig app)
                      (string-append "Loading " (ncm-track-title tr) "..."))))
                (nune-save-state! app)
                (ui-spawn-async
                  (lambda ()
                    (let* ((cached-path (nune-cache-audio-path tid))
                           (url (if cached-path cached-path (ncm-song-url tid)))
                           (lrc (ncm-lyrics tid))
                           (simi (ncm-similar-songs tid)))
                      ;; Background-cache remote stream to local SSD for instant replay & seek
                      (if (and (not cached-path) (string? url) (> (string-length url) 8))
                          (nune-cache-audio-async! tid url))
                      (ui-enqueue-main!
                        (lambda ()
                          (if (= my-seq (nune-app-play-seq app))
                              (begin
                                (signal-set! (nune-app-similar-tracks-sig app) simi)
                                (if (pair? lrc)
                                    (signal-set! (nune-app-lyrics-sig app) lrc)
                                    (signal-set! (nune-app-lyrics-sig app)
                                      (list (cons 0.0 (string-append (ncm-track-title tr) " — 暂无同步歌词")))))
                                (if (ui-media-available?)
                                    (if (and (string? url) (> (string-length url) 8))
                                        (begin
                                          (nune-stop-audio! app)
                                          (let ((h (ui-audio-open url)))
                                            (if (> h 0)
                                                (begin
                                                  (nune-app-audio-handle-set! app h)
                                                  (ui-audio-set-volume h
                                                    (untrack (lambda () (signal-get (nune-app-vol-sig app)))))
                                                  (apply-eq-to-handle! app h)
                                                  (signal-set! (nune-app-playing-sig app) #t)
                                                  (signal-set! (nune-app-status-sig app)
                                                    (string-append "Playing · " (ncm-track-artist tr)
                                                                   " — " (ncm-track-title tr))))
                                                (begin
                                                  (signal-set! (nune-app-playing-sig app) #f)
                                                  (signal-set! (nune-app-status-sig app)
                                                    "Stream open failed (network error)")))))
                                        (begin
                                          (signal-set! (nune-app-playing-sig app) #f)
                                          (signal-set! (nune-app-status-sig app)
                                            (string-append "VIP / 版权受限，暂无免费音源 · " (ncm-track-title tr)))))
                                    (signal-set! (nune-app-status-sig app)
                                      "Preview mode (FFmpeg not linked)"))))))))
                  #f))))))

    (define (nune-play-track-at! app idx)
      (nune-play-from-list! app
        (untrack (lambda () (signal-get (nune-app-tracks-sig app))))
        idx
        (untrack (lambda () (signal-get (nune-app-chart-name-sig app))))))

    (define (nune-toggle-play! app)
      (let ((h (nune-app-audio-handle app)))
        (if (> h 0)
            (if (untrack (lambda () (signal-get (nune-app-playing-sig app))))
                (begin (ui-audio-pause h) (signal-set! (nune-app-playing-sig app) #f))
                (begin (ui-audio-play h) (signal-set! (nune-app-playing-sig app) #t)))
            (nune-play-from-list! app
              (untrack (lambda () (signal-get (nune-app-queue-sig app))))
              (untrack (lambda () (signal-get (nune-app-current-idx-sig app))))))))

    (define (nune-next-track! app)
      (let* ((q (untrack (lambda () (signal-get (nune-app-queue-sig app)))))
             (n (length q))
             (cur (untrack (lambda () (signal-get (nune-app-current-idx-sig app)))))
             (shuf? (untrack (lambda () (signal-get (nune-app-shuffle-sig app))))))
        (if (> n 0)
            (let ((nxt (if (and shuf? (> n 1))
                           (modulo (+ cur 1 (modulo (+ (* cur 7) (nune-app-play-seq app) 3) (- n 1))) n)
                           (modulo (+ cur 1) n))))
              (nune-play-from-list! app q nxt)))))

    (define (nune-prev-track! app)
      (let* ((q (untrack (lambda () (signal-get (nune-app-queue-sig app)))))
             (n (length q))
             (cur (untrack (lambda () (signal-get (nune-app-current-idx-sig app))))))
        (if (> n 0)
            (nune-play-from-list! app q (modulo (- cur 1) n)))))

    (define (nune-seek! app target)
      (signal-set! (nune-app-pos-sec-sig app) target)
      (signal-set! (nune-app-pos-sec-int-sig app) (exact (floor (max 0.0 target))))
      (let ((h (nune-app-audio-handle app)))
        (if (> h 0) (ui-audio-seek h target))))

    (define (nune-set-volume! app nv)
      (let ((clamped (max 0.0 (min 1.0 nv)))
            (h (nune-app-audio-handle app)))
        (signal-set! (nune-app-vol-sig app) clamped)
        (if (> h 0) (ui-audio-set-volume h clamped))
        (nune-save-state! app)))

    (define (nune-set-eq-band! app band-idx db)
      (let* ((old (untrack (lambda () (signal-get (nune-app-eq-gains-sig app)))))
             (nv (vector-copy old)))
        (vector-set! nv band-idx (max -12.0 (min 12.0 (inexact db))))
        (signal-set! (nune-app-eq-gains-sig app) nv)
        (apply-eq-to-handle! app (nune-app-audio-handle app))
        (nune-save-state! app)))

    (define (nune-set-eq-vec! app vec)
      (let ((nv (vector-copy vec)))
        (signal-set! (nune-app-eq-gains-sig app) nv)
        (apply-eq-to-handle! app (nune-app-audio-handle app))
        (nune-save-state! app)))

    (define (nune-cycle-viz! app)
      (signal-update! (nune-app-viz-mode-sig app) next-viz-mode)
      (nune-save-state! app))

    (define (nune-remove-from-queue! app idx)
      (let* ((q (untrack (lambda () (signal-get (nune-app-queue-sig app)))))
             (cur (untrack (lambda () (signal-get (nune-app-current-idx-sig app))))))
        (if (and (> (length q) 1) (>= idx 0) (< idx (length q)))
            (let ((nq (let loop ((xs q) (i 0) (acc '()))
                        (cond ((null? xs) (reverse acc))
                              ((= i idx) (loop (cdr xs) (+ i 1) acc))
                              (else (loop (cdr xs) (+ i 1) (cons (car xs) acc)))))))
              (signal-set! (nune-app-queue-sig app) nq)
              (if (< idx cur)
                  (signal-set! (nune-app-current-idx-sig app) (- cur 1))
                  (if (>= cur (length nq))
                      (signal-set! (nune-app-current-idx-sig app) (- (length nq) 1))))
              (nune-save-state! app)))))

    (define (nune-toggle-like! app . opt-tr)
      (let* ((tr (if (pair? opt-tr) (car opt-tr) (untrack (lambda () (nune-current-track app)))))
             (tid (ncm-track-id tr))
             (cur (untrack (lambda () (signal-get (nune-app-liked-ids-sig app)))))
             (was-liked? (and (memv tid cur) #t))
             (next-like? (not was-liked?)))
        (if was-liked?
            (signal-set! (nune-app-liked-ids-sig app)
              (let loop ((xs cur) (acc '()))
                (cond ((null? xs) (reverse acc))
                      ((= (car xs) tid) (loop (cdr xs) acc))
                      (else (loop (cdr xs) (cons (car xs) acc))))))
            (signal-set! (nune-app-liked-ids-sig app) (cons tid cur)))
        (if (nune-app-live-fetch? app)
            (ui-spawn-async
              (lambda ()
                (let ((ok? (ncm-like-song tid next-like?)))
                  (ui-enqueue-main!
                    (lambda ()
                      (signal-set! (nune-app-status-sig app)
                        (string-append (if next-like? "已收藏 · " "已取消收藏 · ")
                                       (ncm-track-title tr)
                                       (if ok? " (云端已同步)" " (本地)")))))))
              #f))))

    (define (nune-cycle-repeat! app)
      (let ((r (untrack (lambda () (signal-get (nune-app-repeat-sig app))))))
        (signal-set! (nune-app-repeat-sig app)
          (cond ((eq? r 'off) 'all) ((eq? r 'all) 'one) (else 'off)))
        (nune-save-state! app)))

    ;; ---- Deep-Link Navigation & Remote Catalog Loaders ----------------
    (define (nune-open-artist! app artist-id artist-name)
      (if (and (string? artist-name) (> (string-length artist-name) 0))
          (begin
            (nune-app-artist-seq-set! app (+ (nune-app-artist-seq app) 1))
            (let* ((my-seq (nune-app-artist-seq app))
                   (local-matches
                     (let loop ((xs (untrack (lambda () (signal-get (nune-app-tracks-sig app))))) (acc '()))
                       (if (null? xs) (reverse acc)
                           (loop (cdr xs)
                                 (if (string=? (ncm-track-artist (car xs)) artist-name)
                                     (cons (car xs) acc) acc))))))
              (signal-set! (nune-app-active-artist-sig app) (list artist-id artist-name))
              (signal-set! (nune-app-artist-tracks-sig app) local-matches)
              (signal-set! (nune-app-artist-loading-sig app) #t)
              (signal-set! (nune-app-status-sig app) (string-append "Loading artist: " artist-name "..."))
              (nune-switch-view! app 'artist)
              (if (nune-app-live-fetch? app)
                  (ui-spawn-async
                    (lambda ()
                      (let ((ts (ncm-artist-tracks artist-id artist-name 30)))
                        (ui-enqueue-main!
                          (lambda ()
                            (if (= my-seq (nune-app-artist-seq app))
                                (begin
                                  (signal-set! (nune-app-artist-loading-sig app) #f)
                                  (if (pair? ts)
                                      (begin
                                        (signal-set! (nune-app-artist-tracks-sig app) ts)
                                        (signal-set! (nune-app-status-sig app)
                                          (string-append artist-name " · " (number->string (length ts)) " tracks")))
                                      (signal-set! (nune-app-status-sig app)
                                        (string-append artist-name " · local catalog")))))))))
                    #f)
                  (signal-set! (nune-app-artist-loading-sig app) #f))))))

    (define (nune-open-album! app album-id album-name artist-id artist-name cover-url)
      (if (and (string? album-name) (> (string-length album-name) 0))
          (begin
            (nune-app-album-seq-set! app (+ (nune-app-album-seq app) 1))
            (let* ((my-seq (nune-app-album-seq app))
                   (pool (append (untrack (lambda () (signal-get (nune-app-tracks-sig app))))
                                 (untrack (lambda () (signal-get (nune-app-artist-tracks-sig app))))))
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
                (signal-set! (nune-app-active-album-sig app)
                  (list album-id album-name artist-id artist-name init-cover))
                (signal-set! (nune-app-album-tracks-sig app) local-matches)
                (signal-set! (nune-app-album-loading-sig app) #t)
                (signal-set! (nune-app-status-sig app) (string-append "Loading album: " album-name "..."))
                (nune-switch-view! app 'album)
                (if (nune-app-live-fetch? app)
                    (ui-spawn-async
                      (lambda ()
                        (let* ((ts (ncm-album-tracks album-id album-name artist-name))
                               (best-cover (if (> (string-length init-cover) 0)
                                               init-cover
                                               (if (pair? ts) (ncm-track-cover-url (car ts)) ""))))
                          (ui-enqueue-main!
                            (lambda ()
                              (if (= my-seq (nune-app-album-seq app))
                                  (begin
                                    (signal-set! (nune-app-album-loading-sig app) #f)
                                    (if (and (= (string-length init-cover) 0)
                                             (> (string-length best-cover) 0))
                                        (signal-set! (nune-app-active-album-sig app)
                                          (list album-id album-name artist-id artist-name best-cover)))
                                    (if (pair? ts)
                                        (begin
                                          (signal-set! (nune-app-album-tracks-sig app) ts)
                                          (signal-set! (nune-app-status-sig app)
                                            (string-append album-name " · " (number->string (length ts)) " tracks")))
                                        (signal-set! (nune-app-status-sig app)
                                          (string-append album-name " · local catalog")))))))))
                      #f)
                    (signal-set! (nune-app-album-loading-sig app) #f)))))))

    (define (nune-load-chart! app chart-id label)
      (signal-set! (nune-app-chart-name-sig app) label)
      (signal-set! (nune-app-selected-artist app) "ALL ARTISTS")
      (signal-set! (nune-app-tracks-limit-sig app) 20)
      (signal-set! (nune-app-fm-mode-sig app) #f)
      (signal-set! (nune-app-status-sig app) (string-append "Fetching " label "..."))
      (ui-spawn-async
        (lambda ()
          (let ((ts (ncm-playlist chart-id 60)))
            (ui-enqueue-main!
              (lambda ()
                (if (pair? ts)
                    (begin
                      (signal-set! (nune-app-tracks-sig app) ts)
                      (signal-set! (nune-app-status-sig app)
                        (string-append label " · " (number->string (length ts)) " tracks loaded")))
                    (signal-set! (nune-app-status-sig app) "Offline catalog active"))))))
        #f))

    (define (nune-load-more-tracks! app)
      (let* ((cur (untrack (lambda () (signal-get (nune-app-tracks-limit-sig app)))))
             (tot (length (untrack (lambda () (signal-get (nune-app-tracks-sig app)))))))
        (if (< cur tot)
            (signal-set! (nune-app-tracks-limit-sig app) (min tot (+ cur 20))))))

    (define (nune-open-playlist! app pid name)
      (nune-load-chart! app pid name)
      (signal-set! (nune-app-col-tab-sig app) 'songs)
      (nune-switch-view! app 'collection))

    (define (nune-add-track-to-playlist! app pid pname tr)
      (signal-set! (nune-app-status-sig app) (string-append "正在添加到「" pname "」..."))
      (ui-spawn-async
        (lambda ()
          (let ((ok? (ncm-playlist-add-track pid (ncm-track-id tr))))
            (ui-enqueue-main!
              (lambda ()
                (signal-set! (nune-app-status-sig app)
                  (if ok?
                      (string-append "已添加到「" pname "」· " (ncm-track-title tr))
                      (string-append "添加失败（需拥有该歌单权限）· " pname)))))))
        #f))

    (define (nune-reset-user-library! app)
      (set! user-sync-seq (+ user-sync-seq 1))
      (batch
        (lambda ()
          (signal-set! (nune-app-liked-ids-sig app) '())
          (signal-set! (nune-app-user-playlists-sig app) '())
          (signal-set! (nune-app-sub-artists-sig app) '())
          (signal-set! (nune-app-sub-albums-sig app) '())
          (signal-set! (nune-app-daily-tracks-sig app) '()))))

    (define (nune-sync-user-library! app uid)
      (set! user-sync-seq (+ user-sync-seq 1))
      (let ((my-seq user-sync-seq))
        (if (and (nune-app-live-fetch? app) (number? uid) (> uid 0))
            (ui-spawn-async
              (lambda ()
                (let ((likes (ncm-user-likelist uid))
                      (pls   (ncm-user-playlists uid 40 0))
                      (ars   (ncm-sub-artists 40 0))
                      (als   (ncm-sub-albums 40 0))
                      (daily (ncm-daily-recommend)))
                  (ui-enqueue-main!
                    (lambda ()
                      (if (= my-seq user-sync-seq)
                          (batch
                            (lambda ()
                              (signal-set! (nune-app-liked-ids-sig app) likes)
                              (signal-set! (nune-app-user-playlists-sig app) pls)
                              (signal-set! (nune-app-sub-artists-sig app) ars)
                              (signal-set! (nune-app-sub-albums-sig app) als)
                              (signal-set! (nune-app-daily-tracks-sig app) daily)
                              (signal-set! (nune-app-status-sig app)
                                (string-append "个人资料库已同步 · "
                                               (number->string (length likes)) " 收藏 · "
                                               (number->string (length pls)) " 歌单")))))))))
              #f))))

    (define (nune-load-daily-rec! app)
      (signal-set! (nune-app-status-sig app) "正在获取每日推荐...")
      (ui-spawn-async
        (lambda ()
          (let ((ts (ncm-daily-recommend)))
            (ui-enqueue-main!
              (lambda ()
                (if (pair? ts)
                    (begin
                      (signal-set! (nune-app-daily-tracks-sig app) ts)
                      (signal-set! (nune-app-tracks-sig app) ts)
                      (signal-set! (nune-app-tracks-limit-sig app) 20)
                      (signal-set! (nune-app-chart-name-sig app) "每日推荐 · DAILY 30")
                      (signal-set! (nune-app-status-sig app)
                        (string-append "每日推荐 · " (number->string (length ts)) " 首"))))))))
        #f))

    (define (nune-start-personal-fm! app)
      (signal-set! (nune-app-fm-mode-sig app) #t)
      (signal-set! (nune-app-status-sig app) "正在启动私人 FM 雷达...")
      (ui-spawn-async
        (lambda ()
          (let ((ts (ncm-personal-fm)))
            (ui-enqueue-main!
              (lambda ()
                (if (pair? ts)
                    (begin
                      (nune-play-from-list! app ts 0 "私人 FM · RADAR")
                      (nune-switch-view! app 'nowplaying))
                    (signal-set! (nune-app-status-sig app) "私人 FM 暂时不可用"))))))
        #f))

    (define (nune-run-search! app . opt-q)
      (let ((q (if (pair? opt-q) (car opt-q)
                   (untrack (lambda () (text-buffer-text (nune-app-search-buf app)))))))
        (if (> (string-length q) 0)
            (begin
              (signal-set! (nune-app-search-query-sig app) q)
              (signal-set! (nune-app-search-offset-sig app) 0)
              (signal-set! (nune-app-search-loading-sig app) #t)
              (signal-set! (nune-app-status-sig app) (string-append "Searching for \"" q "\"..."))
              (nune-switch-view! app 'search)
              (ui-spawn-async
                (lambda ()
                  (let ((ts (ncm-search q 25 0)))
                    (ui-enqueue-main!
                      (lambda ()
                        (signal-set! (nune-app-search-loading-sig app) #f)
                        (if (pair? ts)
                            (begin
                              (signal-set! (nune-app-search-tracks-sig app) ts)
                              (signal-set! (nune-app-search-offset-sig app) (length ts))
                              (signal-set! (nune-app-status-sig app)
                                (string-append "Found " (number->string (length ts)) " tracks for \"" q "\"")))
                            (begin
                              (signal-set! (nune-app-search-tracks-sig app) '())
                              (signal-set! (nune-app-status-sig app) "No results found")))))))
                #f)))))

    (define (nune-load-more-search! app)
      (let ((q (untrack (lambda () (signal-get (nune-app-search-query-sig app)))))
            (off (untrack (lambda () (signal-get (nune-app-search-offset-sig app)))))
            (busy? (untrack (lambda () (signal-get (nune-app-search-loading-sig app))))))
        (if (and (not busy?) (> (string-length q) 0) (< off 150))
            (begin
              (signal-set! (nune-app-search-loading-sig app) #t)
              (ui-spawn-async
                (lambda ()
                  (let ((more (ncm-search q 25 off)))
                    (ui-enqueue-main!
                      (lambda ()
                        (signal-set! (nune-app-search-loading-sig app) #f)
                        (if (pair? more)
                            (let ((merged (append (untrack (lambda () (signal-get (nune-app-search-tracks-sig app))))
                                                  more)))
                              (signal-set! (nune-app-search-tracks-sig app) merged)
                              (signal-set! (nune-app-search-offset-sig app) (+ off (length more)))))))))
                #f)))))

    (define (nune-start-poller! app)
      (if (nune-app-live-fetch? app)
          (begin
            (nune-restore-playback! app)
            (nune-load-chart! app ncm-chart-hot "热歌榜 · HOT 50")
            (ui-spawn-async
              (lambda ()
                (let loop ((tick 0))
                  (let* ((h (nune-app-audio-handle app))
                         (is-pl (untrack (lambda () (signal-get (nune-app-playing-sig app)))))
                         (cur-view (untrack (lambda () (signal-get (nune-app-view-sig app)))))
                         (viz-visible? (or (eq? cur-view 'nowplaying) (eq? cur-view 'quickplay))))
                    ;; Adaptive cadence: 12Hz on visualizer views, 4Hz on browse views, idle when paused
                    (virtual-thread-sleep!
                      (cond ((and (> h 0) is-pl viz-visible?) 0.08)
                            ((and (> h 0) is-pl) 0.25)
                            (else 0.35)))
                    (if (> h 0)
                        (ui-enqueue-main!
                          (lambda ()
                            (let ((cur-h (nune-app-audio-handle app))
                                  (bv (nune-app-status-bv app)))
                              (if (and (> cur-h 0) (= (ui-audio-status cur-h bv) 0))
                                  (let ((pl (= (bv-ref-i32-le bv 0) 1))
                                        (ended (= (bv-ref-i32-le bv 4) 1))
                                        (pos (bv-ref-f32-le bv 8))
                                        (dur (bv-ref-f32-le bv 12)))
                                    (if (or pl ended
                                            (not (eq? pl (untrack (lambda () (signal-get (nune-app-playing-sig app)))))))
                                        (let ((spec (if (and pl viz-visible?) (make-vector 16 0.0) #f)))
                                          (if spec
                                              (let sloop ((i 0))
                                                (if (< i 16)
                                                    (begin
                                                      (vector-set! spec i (bv-ref-f32-le bv (+ 20 (* i 4))))
                                                      (sloop (+ i 1))))))
                                          (batch
                                            (lambda ()
                                              (signal-set! (nune-app-playing-sig app) pl)
                                              (signal-set! (nune-app-pos-sec-sig app) pos)
                                              (let ((pi (exact (floor (max 0.0 pos)))))
                                                (if (not (= pi (untrack (lambda () (signal-get (nune-app-pos-sec-int-sig app))))))
                                                    (signal-set! (nune-app-pos-sec-int-sig app) pi)))
                                              (if (> dur 1.0) (signal-set! (nune-app-dur-sec-sig app) dur))
                                              (if spec (signal-set! (nune-app-spectrum-sig app) spec))))))
                                    (if (and pl (= (modulo tick 80) 0))
                                        (nune-save-state! app))
                                    (if ended
                                        (let ((rep (untrack (lambda () (signal-get (nune-app-repeat-sig app)))))
                                              (fm? (untrack (lambda () (signal-get (nune-app-fm-mode-sig app)))))
                                              (q (untrack (lambda () (signal-get (nune-app-queue-sig app)))))
                                              (ci (untrack (lambda () (signal-get (nune-app-current-idx-sig app))))))
                                          (nune-stop-audio! app)
                                          (cond
                                            ((eq? rep 'one)
                                             (nune-play-from-list! app q ci))
                                            ((and fm? (>= (+ ci 1) (length q)))
                                             (nune-start-personal-fm! app))
                                            ((eq? rep 'all)
                                             (nune-next-track! app))
                                            ((< (+ ci 1) (length q))
                                             (nune-play-from-list! app q (+ ci 1))))))))))))
                    (loop (+ tick 1)))))
              #f))))))
