; (npl ui music nune-detail) — Artist, Album, Now Playing Views & Transport Bar.
(define-library (npl ui music nune-detail)
  (export build-artist-view build-album-view
          build-now-playing-view build-transport-bar)
  (import (scheme base)
          (scheme inexact)
          (npl ui)
          (npl ui signal)
          (npl ui canvas)
          (npl ui path)
          (npl ui primitives)
          (npl ui components)
          (npl ui ds zune)
          (npl ui music netease)
          (npl ui music nune-icons)
          (npl ui music nune-viz)
          (npl ui music nune-state)
          (npl ui music nune-browse))
  (begin
    (define (back-link app)
      (let ((dark-sig (nune-app-dark-sig app)))
        (pressable
          (lambda (_) (nune-switch-view! app (untrack (lambda () (signal-get (nune-app-prev-view-sig app))))))
          (lambda (h _a _f)
            `(text (font-size 11.0 weight 700 wrap none
                    color ,(lambda () (if (signal-get h) ZUNE-MAGENTA (zune-color dark-sig 'muted))))
                   "← BACK")))))

    ;; ---- View 3: artist (Artist Profile: Albums + Top Songs) ----------
    (define (build-artist-view app)
      (let* ((dark-sig (nune-app-dark-sig app))
             (ar-tracks-sig (nune-app-artist-tracks-sig app))
             (artist-albums (make-computed (lambda () (extract-albums (signal-get ar-tracks-sig)))))
             (dir (untrack (lambda () (signal-get (nune-app-pivot-dir-sig app)))))
             (ar-info (untrack (lambda () (signal-get (nune-app-active-artist-sig app)))))
             (ar-name (list-ref ar-info 1))
             (art-sig (make-computed
                        (lambda ()
                          (let ((ts (signal-get ar-tracks-sig)))
                            (if (pair? ts)
                                (signal-get (nune-get-cover-sig app (ncm-track-cover-url (car ts))))
                                -1))))))
        `(box (flex 1 direction column gap 18 padding (12 36 16 36) clip #t
               ,@(zune-enter (nune-app-live-fetch? app) (* 48.0 dir) 0.0 1.0 zune-metro-decel))
           ;; Top Breadcrumb + Metro Artist Header
           (box (height 94 flex-shrink 0 direction row align center justify space-between)
             (box (direction row align center gap 16)
               ,(zune-thumb-tile 72 art-sig ar-name)
               (box (direction column gap 6)
                 ,(back-link app)
                 (text (font-size 38.0 weight 300 wrap none
                        color ,(lambda () (zune-color dark-sig 'text)))
                       ,(lambda () (list-ref (signal-get (nune-app-active-artist-sig app)) 1)))
                 (text (font-size 12.0 weight 500 wrap none
                        color ,(lambda () (zune-color dark-sig 'muted)))
                       ,(lambda ()
                          (let ((ts (signal-get ar-tracks-sig))
                                (als (signal-get artist-albums)))
                            (if (signal-get (nune-app-artist-loading-sig app))
                                "Loading artist catalog..."
                                (string-append (number->string (length als)) " albums  ·  "
                                               (number->string (length ts)) " top tracks")))))))
             (box (direction row align center gap 10)
               ,(zune-primary-button "▶ PLAY ALL" 36
                  (lambda ()
                    (let ((ts (untrack (lambda () (signal-get ar-tracks-sig)))))
                      (if (pair? ts) (nune-play-from-list! app ts 0)))))
               ,(zune-secondary-button dark-sig "SHUFFLE" 36
                  (lambda ()
                    (signal-set! (nune-app-shuffle-sig app) #t)
                    (let ((ts (untrack (lambda () (signal-get ar-tracks-sig)))))
                      (if (pair? ts) (nune-play-from-list! app ts 0)))))))

           ;; Body: Left Albums Grid + Right Top Songs List
           (box (flex 1 direction row gap 28 clip #t)
             (box (width 326 flex-shrink 0 direction column gap 10 clip #t)
               (box (height 18 flex-shrink 0 justify center)
                 (text (font-size 11.0 weight 700 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                       "ALBUMS"))
               ,(zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 172.0))) 0
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get artist-albums) 2)))
                    (lambda (row) (map (lambda (x) (list-ref x 1)) row))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 10 margin (0 0 10 0))
                           ,@(map (lambda (al) (nune-album-card app al 148)) row)))))))
             (box (flex 1 direction column gap 10 clip #t)
               (box (height 18 flex-shrink 0 justify center)
                 (text (font-size 11.0 weight 700 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                       "TOP SONGS"))
               ,(zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 172.0))) 2
                  (ui-for
                    (make-computed (lambda () (index-tracks (signal-get ar-tracks-sig) #f)))
                    (lambda (p) (ncm-track-id (cdr p)))
                    (lambda (pair-sig)
                      (nune-track-row app pair-sig 'artist
                        (lambda (idx)
                          (nune-play-from-list! app
                            (untrack (lambda () (signal-get ar-tracks-sig))) idx)))))))))))

    ;; ---- View 4: album (Album Detail: Artwork + Artist Link + Tracklist)
    (define (build-album-view app)
      (let* ((dark-sig (nune-app-dark-sig app))
             (live? (nune-app-live-fetch? app))
             (al-sig (nune-app-active-album-sig app))
             (al-tracks-sig (nune-app-album-tracks-sig app))
             (dir (untrack (lambda () (signal-get (nune-app-pivot-dir-sig app)))))
             (al-info (untrack (lambda () (signal-get al-sig))))
             (al-name (list-ref al-info 1)))
        `(box (flex 1 direction row gap 36 padding (16 40 16 40) clip #t
               ,@(zune-enter live? (* 48.0 dir) 0.0 1.0 zune-metro-decel))
           ;; Left: Album Cover + Metadata + Play Album
           (box (width 260 direction column gap 14
                 ,@(zune-enter live? 0.0 14.0 0.95 zune-spring-smooth))
             ,(back-link app)
             (box (width 240 height 240
                   shadow-color #x00000055 shadow-blur 20.0 shadow-oy 8.0
                   while-hover ((scale 1.02))
                   transition (,zune-spring-smooth))
               ,(zune-cover-tile 240 (nune-app-album-cover-sig app)
                  (lambda () (list-ref (signal-get al-sig) 1))
                  (lambda () (list-ref (signal-get al-sig) 3))
                  (zune-string-hash al-name)))
             (box (direction column gap 6)
               (text (font-size 10.0 weight 700 wrap none color ,ZUNE-ORANGE) "ALBUM")
               (text (font-size 24.0 weight 300 wrap none
                      color ,(lambda () (zune-color dark-sig 'text)))
                     ,(lambda () (list-ref (signal-get al-sig) 1)))
               ,(pressable
                  (lambda (_)
                    (let ((info (untrack (lambda () (signal-get al-sig)))))
                      (nune-open-artist! app (list-ref info 2) (list-ref info 3))))
                  (lambda (h _a _f)
                    `(text (font-size 14.0 weight 600 wrap none
                            color ,(lambda () (if (signal-get h) ZUNE-MAGENTA ZUNE-ORANGE)))
                           ,(lambda () (string-append (list-ref (signal-get al-sig) 3) " →")))))
               (text (font-size 11.0 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                     ,(lambda ()
                        (let ((ts (signal-get al-tracks-sig)))
                          (if (signal-get (nune-app-album-loading-sig app))
                              "Loading tracks..."
                              (string-append (number->string (length ts)) " tracks"))))))
             ,(zune-primary-button "▶ PLAY ALBUM" 38
                (lambda ()
                  (let ((ts (untrack (lambda () (signal-get al-tracks-sig)))))
                    (if (pair? ts) (nune-play-from-list! app ts 0))))))

           ;; Right: Numbered Album Tracklist
           (box (flex 1 direction column gap 10 clip #t)
             (box (height 18 flex-shrink 0 justify center)
               (text (font-size 11.0 weight 700 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                     "TRACKLIST"))
             ,(zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 66.0))) 2
                (ui-for
                  (make-computed (lambda () (index-tracks (signal-get al-tracks-sig) #f)))
                  (lambda (p) (ncm-track-id (cdr p)))
                  (lambda (pair-sig)
                    (let* ((p (untrack (lambda () (signal-get pair-sig))))
                           (tr (cdr p)))
                      (pressable
                        (lambda (_)
                          (nune-play-from-list! app
                            (untrack (lambda () (signal-get al-tracks-sig)))
                            (car (untrack (lambda () (signal-get pair-sig))))))
                        (lambda (h _a _f)
                          `(box (direction row align center justify space-between height 40 padding (0 12) gap 12
                                 while-hover ((translate-x 4.0))
                                 while-tap ((scale 0.99))
                                 transition (,zune-spring-snappy)
                                 bg ,(lambda ()
                                       (cond
                                         ((nune-is-current-track? app tr) (zune-color dark-sig 'surface-hi))
                                         ((signal-get h) (zune-color dark-sig 'hover))
                                         (else 0))))
                             (box (flex 1 direction row align center gap 14 clip #t)
                               (text (font-size 12.0 weight 700 wrap none
                                      color ,(lambda ()
                                               (if (nune-is-current-track? app tr)
                                                   ZUNE-MAGENTA (zune-color dark-sig 'muted))))
                                     ,(lambda () (format-track-num (car (signal-get pair-sig)))))
                               (text (font-size 14.0
                                      weight ,(lambda () (if (nune-is-current-track? app tr) 700 400))
                                      wrap none
                                      color ,(lambda ()
                                               (if (nune-is-current-track? app tr)
                                                   ZUNE-MAGENTA (zune-color dark-sig 'text))))
                                     ,(ncm-track-title tr))
                               ,@(zune-fee-badge (ncm-track-fee tr)))
                             (text (font-size 12.0 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                                   ,(ncm-format-ms (ncm-track-duration-ms tr))))))))))))))

    ;; ---- View 5: now playing (Kinetic Stage + Spectrum + Synced LRC) --
    (define (build-now-playing-view app)
      (let ((dark-sig (nune-app-dark-sig app))
            (live? (nune-app-live-fetch? app))
            (dir (untrack (lambda () (signal-get (nune-app-pivot-dir-sig app))))))
        `(box (flex 1 direction row gap 40 padding (24 44 24 44) align center clip #t
               ,@(zune-enter live? (* 48.0 dir) 0.0 1.0 zune-metro-decel))
           ;; Left: Clickable Album Art + Live 16-Band Spectrum
           (box (width 300 direction column gap 18
                 ,@(zune-enter live? 0.0 16.0 0.94 zune-spring-smooth))
             ,(pressable
                (lambda (_)
                  (let ((tr (untrack (lambda () (nune-current-track app)))))
                    (nune-open-album! app (ncm-track-album-id tr) (ncm-track-album tr)
                                      (ncm-track-artist-id tr) (ncm-track-artist tr)
                                      (ncm-track-cover-url tr))))
                (lambda (_h _a _f)
                  `(box (width 300 height 300
                         shadow-color #x00000066 shadow-blur 24.0 shadow-oy 10.0
                         while-hover ((scale 1.02))
                         while-tap ((scale 0.98))
                         transition (,zune-spring-smooth))
                     ,(zune-cover-tile 300 (nune-app-cover-id-sig app)
                        (lambda () (ncm-track-title (nune-current-track app)))
                        (lambda () (ncm-track-artist (nune-current-track app)))
                        (untrack (lambda () (signal-get (nune-app-current-idx-sig app))))))))
             (box (direction column gap 6)
               (box (direction row align center justify space-between)
                 (text (font-size 10.0 weight 700 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                       ,(lambda ()
                          (string-append "VISUALIZER · " (viz-mode-label (signal-get (nune-app-viz-mode-sig app))))))
                 (text (font-size 9.5 weight 600 wrap none color ,ZUNE-ORANGE) "CLICK TO SWITCH"))
               ,(nune-visualizer-widget 300 68
                  (nune-app-spectrum-sig app)
                  (nune-app-viz-mode-sig app)
                  (lambda () (nune-cycle-viz! app)))))

           ;; Right: Giant Metro Typography + Deep Links + Synced Lyrics
           (box (flex 1 direction column gap 16 clip #t)
             (box (direction column gap 8)
               (box (direction row align center gap 10)
                 (text (font-size 11.0 weight 700 wrap none color ,ZUNE-ORANGE)
                       "NOW PLAYING · NUNE")
                 ,(ui-show (make-computed (lambda () (= (ncm-track-fee (nune-current-track app)) 1)))
                    (lambda ()
                      `(box (height 16 padding (0 6) radius 2.0 align center justify center
                             bg #xD4A01733 border-width 1.0 border-color #xD4A017CC)
                         (text (font-size 9.5 weight 800 wrap none color #xF5C842FF) "VIP 专享"))))
                 ,(ui-show (make-computed (lambda () (= (ncm-track-fee (nune-current-track app)) 4)))
                    (lambda ()
                      `(box (height 16 padding (0 6) radius 2.0 align center justify center
                             bg #xF36F2133 border-width 1.0 border-color #xF36F21CC)
                         (text (font-size 9.5 weight 800 wrap none color #xF36F21FF) "付费专辑")))))
               (text (font-size 42.0 weight 300 wrap none
                      color ,(lambda () (zune-color dark-sig 'text)))
                     ,(lambda () (ncm-track-title (nune-current-track app))))
               (box (direction row align center gap 10)
                 ,(pressable
                    (lambda (_)
                      (let ((tr (untrack (lambda () (nune-current-track app)))))
                        (nune-open-artist! app (ncm-track-artist-id tr) (ncm-track-artist tr))))
                    (lambda (h _a _f)
                      `(box (padding (3 8)
                             bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'surface-hi) 0)))
                         (text (font-size 16.0 weight 600 wrap none
                                color ,(lambda () (if (signal-get h) ZUNE-MAGENTA (zune-color dark-sig 'text))))
                               ,(lambda () (string-append (ncm-track-artist (nune-current-track app)) " →"))))))
                 (text (font-size 16.0 wrap none color ,(lambda () (zune-color dark-sig 'subtle))) "·")
                 ,(pressable
                    (lambda (_)
                      (let ((tr (untrack (lambda () (nune-current-track app)))))
                        (nune-open-album! app (ncm-track-album-id tr) (ncm-track-album tr)
                                          (ncm-track-artist-id tr) (ncm-track-artist tr)
                                          (ncm-track-cover-url tr))))
                    (lambda (h _a _f)
                      `(box (padding (3 8)
                             bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'surface-hi) 0)))
                         (text (font-size 16.0 weight 500 wrap none
                                color ,(lambda () (if (signal-get h) ZUNE-MAGENTA (zune-color dark-sig 'muted))))
                               ,(lambda () (string-append (ncm-track-album (nune-current-track app)) " →"))))))))
             (box (width 160 height 3 bg ,ZUNE-ORANGE bg2 ,ZUNE-MAGENTA grad-dir 1))
             ;; Bounded, Word-Wrapped Lyrics Container (never overlaps album art)
             (box (flex 1 direction column gap 8 padding (6 0) clip #t)
               (text (font-size 10.0 weight 700 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                     "LYRICS")
               (box (max-width 640 direction column gap 8 clip #t)
                 ,(ui-for
                    (make-computed
                      (lambda ()
                        (let* ((lrc (signal-get (nune-app-lyrics-sig app)))
                               (active (ncm-lyric-at-time lrc (signal-get (nune-app-pos-sec-sig app))))
                               (start (max 0 (- active 2))))
                          (let loop ((xs lrc) (i 0) (acc '()))
                            (if (or (null? xs) (>= i (+ start 6)))
                                (reverse acc)
                                (if (>= i start)
                                    (loop (cdr xs) (+ i 1)
                                          (cons (list i (= i active) (cdar xs)) acc))
                                    (loop (cdr xs) (+ i 1) acc)))))))
                    (lambda (row) (car row))
                    (lambda (row-sig)
                      `(box (max-width 640 clip #t ,@(zune-enter live? 0.0 8.0 1.0 zune-metro-decel))
                         (text (font-size ,(lambda () (if (cadr (signal-get row-sig)) 20.0 14.5))
                                weight ,(lambda () (if (cadr (signal-get row-sig)) 700 400))
                                wrap word
                                color ,(lambda ()
                                         (if (cadr (signal-get row-sig))
                                             ZUNE-MAGENTA
                                             (zune-color dark-sig 'muted))))
                               ,(lambda () (list-ref (signal-get row-sig) 2))))))))
             ;; Immersive Discovery: Similar Songs ("More Like This")
             ,(ui-show (make-computed (lambda () (pair? (signal-get (nune-app-similar-tracks-sig app)))))
                (lambda ()
                  `(box (direction column gap 6 padding (6 0 0 0) flex-shrink 0 clip #t)
                     (text (font-size 10.0 weight 700 wrap none color ,ZUNE-ORANGE)
                           "MORE LIKE THIS · 相似歌曲发现")
                     (box (direction row flex-wrap wrap gap 8)
                       ,(ui-for
                          (make-computed (lambda () (index-tracks (signal-get (nune-app-similar-tracks-sig app)) 5)))
                          (lambda (p) (ncm-track-id (cdr p)))
                          (lambda (p-sig)
                            (let* ((p (untrack (lambda () (signal-get p-sig))))
                                   (tr (cdr p)))
                              (pressable
                                (lambda (_)
                                  (nune-play-from-list! app
                                    (untrack (lambda () (signal-get (nune-app-similar-tracks-sig app))))
                                    (car p)
                                    "SIMILAR · 相似发现"))
                                (lambda (h _a _f)
                                  `(box (height 28 padding (0 10) direction row align center gap 6
                                         bg ,(lambda () (if (signal-get h) ZUNE-MAGENTA (zune-color dark-sig 'surface)))
                                         border-width 1.0 border-color ,(lambda () (zune-color dark-sig 'border)))
                                     (text (font-size 11.5 weight 600 wrap none
                                            color ,(lambda () (if (signal-get h) #xFFFFFFFF (zune-color dark-sig 'text))))
                                           ,(string-append (ncm-track-title tr) " · " (ncm-track-artist tr)))))))))))))))))

    ;; ---- Persistent Bottom Transport Bar ------------------------------
    (define (build-transport-bar app)
      (let ((dark-sig (nune-app-dark-sig app))
            (playing-sig (nune-app-playing-sig app))
            (vol-sig (nune-app-vol-sig app)))
        `(box (height 78 flex-shrink 0 direction column
               bg ,(lambda () (zune-color dark-sig 'bar-bg))
               border-width 1.0 border-color ,(lambda () (zune-color dark-sig 'border)))
           ,(zune-scrub-bar dark-sig (nune-app-pos-sec-sig app) (nune-app-dur-sec-sig app)
              window-size-signal (lambda (t) (nune-seek! app t)))

           (box (flex 1 direction row align center justify space-between padding (0 28))
             ;; Track Info + Heart
             (box (width 320 direction row align center gap 12)
               ,(pressable (lambda (_) (nune-switch-view! app 'nowplaying))
                  (lambda (_h _a _f)
                    `(box (width 42 height 42 flex-shrink 0 clip #t
                           while-hover ((scale 1.06))
                           while-tap ((scale 0.94))
                           transition (,zune-spring-snappy))
                       ,(canvas 42 42
                          (lambda (p w h)
                            (let ((cid (signal-get (nune-app-cover-id-sig app)))
                                  (pl (signal-get playing-sig))
                                  (sp (signal-get (nune-app-spectrum-sig app))))
                              (if (> cid 0)
                                  (begin
                                    (painter-image! p cid 0.0 0.0 w h)
                                    (if pl (painter-quad! p 0.0 0.0 w h #x00000055 0.0)))
                                  (painter-quad! p 0.0 0.0 w h ZUNE-MAGENTA 0.0))
                              (if (or (<= cid 0) pl)
                                  (let ((b0 (if pl (max 4.0 (* 16.0 (vector-ref sp 1))) 7.0))
                                        (b1 (if pl (max 5.0 (* 17.0 (vector-ref sp 5))) 13.0))
                                        (b2 (if pl (max 4.0 (* 16.0 (vector-ref sp 10))) 9.0)))
                                    (painter-quad! p 13.0 (- 30.0 b0) 3.0 b0 #xFFFFFFFF 0.0)
                                    (painter-quad! p 19.0 (- 30.0 b1) 3.0 b1 #xFFFFFFFF 0.0)
                                    (painter-quad! p 25.0 (- 30.0 b2) 3.0 b2 #xFFFFFFFF 0.0)))))))))
               (box (flex 1 direction column gap 2 clip #t)
                 ,(pressable (lambda (_) (nune-switch-view! app 'nowplaying))
                    (lambda (h _a _f)
                      `(text (font-size 14.0 weight 600 wrap none
                              color ,(lambda () (if (signal-get h) ZUNE-MAGENTA (zune-color dark-sig 'text))))
                             ,(lambda () (ncm-track-title (nune-current-track app))))))
                 ,(pressable
                    (lambda (_)
                      (let ((tr (untrack (lambda () (nune-current-track app)))))
                        (nune-open-artist! app (ncm-track-artist-id tr) (ncm-track-artist tr))))
                    (lambda (h _a _f)
                      `(text (font-size 11.0 wrap none
                              color ,(lambda () (if (signal-get h) ZUNE-MAGENTA (zune-color dark-sig 'muted))))
                             ,(lambda () (ncm-track-artist (nune-current-track app)))))))
               ,(pressable (lambda (_) (nune-toggle-like! app))
                  (lambda (h _a _f)
                    `(box (width 28 height 28 align center justify center
                           bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0))
                           while-hover ((scale 1.12)) while-tap ((scale 0.88))
                           transition (,zune-spring-snappy))
                       ,(ui-show (make-computed (lambda () (nune-track-liked? app (ncm-track-id (nune-current-track app)))))
                          (lambda () (lucide-icon 'heart-filled 16 ZUNE-MAGENTA)))
                       ,(ui-show (make-computed (lambda () (not (nune-track-liked? app (ncm-track-id (nune-current-track app))))))
                          (lambda () (lucide-icon 'heart 16 (lambda () (zune-color dark-sig 'muted))))))))
               ,(pressable (lambda (_) (signal-set! (nune-app-add-pl-track-sig app)
                                                    (untrack (lambda () (nune-current-track app)))))
                  (lambda (h _a _f)
                    `(box (width 28 height 28 align center justify center
                           bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0)))
                       ,(lucide-icon 'plus 16 (lambda () (if (signal-get h) ZUNE-ORANGE (zune-color dark-sig 'muted))))))))

             ;; Center Playback Controls (Lucide Vector Icons)
             (box (direction row align center gap 16)
               ,(pressable (lambda (_)
                             (signal-update! (nune-app-shuffle-sig app) not)
                             (nune-save-state! app))
                  (lambda (h _a _f)
                    `(box (width 30 height 30 radius 15.0 align center justify center
                           bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0)))
                       ,(lucide-icon 'shuffle 16
                          (lambda () (if (signal-get (nune-app-shuffle-sig app))
                                         ZUNE-MAGENTA (zune-color dark-sig 'muted)))))))
               ,(pressable (lambda (_) (nune-prev-track! app))
                  (lambda (h _a _f)
                    `(box (width 32 height 32 radius 16.0 align center justify center
                           bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0))
                           while-hover ((scale 1.08)) while-tap ((scale 0.90))
                           transition (,zune-spring-snappy))
                       ,(lucide-icon 'skip-back 17 (lambda () (zune-color dark-sig 'text))))))
               ,(pressable (lambda (_) (nune-toggle-play! app))
                  (lambda (h _a _f)
                    `(box (width 44 height 44 radius 22.0 align center justify center
                           bg ,(lambda () (if (signal-get h) ZUNE-MAGENTA 0))
                           border-width 2.0
                           border-color ,(lambda () (if (signal-get playing-sig)
                                                        ZUNE-MAGENTA (zune-color dark-sig 'text)))
                           while-hover ((scale 1.07)) while-tap ((scale 0.90))
                           transition (,zune-spring-snappy))
                       ,(ui-show playing-sig
                          (lambda () (lucide-icon 'pause 18 (lambda () (if (signal-get h) #xFFFFFFFF (zune-color dark-sig 'text))))))
                       ,(ui-show (make-computed (lambda () (not (signal-get playing-sig))))
                          (lambda () (lucide-icon 'play 18 (lambda () (if (signal-get h) #xFFFFFFFF (zune-color dark-sig 'text)))))))))
               ,(pressable (lambda (_) (nune-next-track! app))
                  (lambda (h _a _f)
                    `(box (width 32 height 32 radius 16.0 align center justify center
                           bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0))
                           while-hover ((scale 1.08)) while-tap ((scale 0.90))
                           transition (,zune-spring-snappy))
                       ,(lucide-icon 'skip-forward 17 (lambda () (zune-color dark-sig 'text))))))
               ,(pressable (lambda (_) (nune-cycle-repeat! app))
                  (lambda (h _a _f)
                    `(box (width 30 height 30 radius 15.0 align center justify center
                           bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0)))
                       ,(ui-show (make-computed (lambda () (eq? (signal-get (nune-app-repeat-sig app)) 'one)))
                          (lambda () (lucide-icon 'repeat-1 16 ZUNE-ORANGE)))
                       ,(ui-show (make-computed (lambda () (not (eq? (signal-get (nune-app-repeat-sig app)) 'one))))
                          (lambda ()
                            (lucide-icon 'repeat 16
                              (lambda () (if (eq? (signal-get (nune-app-repeat-sig app)) 'off)
                                             (zune-color dark-sig 'muted) ZUNE-ORANGE)))))))))

             ;; Right: Timecode + EQ + Play Queue + Volume (Lucide Vector Icons)
             (box (width 330 direction row align center justify end gap 8)
               (box (width 82 flex-shrink 0 direction row justify end clip #t)
                 (text (font-size 11.5 font-family mono weight 500 wrap none
                        color ,(lambda () (zune-color dark-sig 'muted)))
                       ,(lambda ()
                          (string-append (format-sec (inexact (signal-get (nune-app-pos-sec-int-sig app))))
                                         " / "
                                         (format-sec (signal-get (nune-app-dur-sec-sig app)))))))
               ,(pressable
                  (lambda (_)
                    (signal-set! (nune-app-queue-open-sig app) #f)
                    (signal-update! (nune-app-eq-open-sig app) not))
                  (lambda (h _a _f)
                    `(box (width 28 height 28 radius 4.0 align center justify center
                           bg ,(lambda () (if (or (signal-get h) (signal-get (nune-app-eq-open-sig app)))
                                              (zune-color dark-sig 'hover) 0)))
                       ,(lucide-icon 'sliders 15
                          (lambda () (if (signal-get (nune-app-eq-open-sig app))
                                         ZUNE-MAGENTA (zune-color dark-sig 'muted)))))))
               ,(pressable
                  (lambda (_)
                    (signal-set! (nune-app-eq-open-sig app) #f)
                    (signal-update! (nune-app-queue-open-sig app) not))
                  (lambda (h _a _f)
                    `(box (width 28 height 28 radius 4.0 align center justify center
                           bg ,(lambda () (if (or (signal-get h) (signal-get (nune-app-queue-open-sig app)))
                                              (zune-color dark-sig 'hover) 0)))
                       ,(lucide-icon 'list-music 16
                          (lambda () (if (signal-get (nune-app-queue-open-sig app))
                                         ZUNE-ORANGE (zune-color dark-sig 'muted)))))))
               ,(let ((last-vol 0.85))
                  (pressable
                    (lambda (_)
                      (let ((v (untrack (lambda () (signal-get vol-sig)))))
                        (nune-set-volume! app
                          (if (> v 0.01)
                              (begin (set! last-vol v) 0.0)
                              (if (> last-vol 0.05) last-vol 0.85)))))
                    (lambda (h _a _f)
                      `(box (width 26 height 26 align center justify center
                             bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0)))
                         ,(ui-show (make-computed (lambda () (<= (signal-get vol-sig) 0.01)))
                            (lambda () (lucide-icon 'volume-mute 15 ZUNE-ORANGE)))
                         ,(ui-show (make-computed (lambda () (> (signal-get vol-sig) 0.01)))
                            (lambda () (lucide-icon 'volume 15 (lambda () (zune-color dark-sig 'muted)))))))))
               ,(zune-volume-slider dark-sig vol-sig
                  (lambda (v) (nune-set-volume! app v))))))))))
