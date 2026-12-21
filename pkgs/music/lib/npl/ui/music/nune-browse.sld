; (npl ui music nune-browse) — Quickplay & Collection Library Views for Nune.
(define-library (npl ui music nune-browse)
  (export nune-album-card nune-artist-card nune-track-row
          build-quickplay-view build-collection-view)
  (import (scheme base)
          (npl ui)
          (npl ui signal)
          (npl ui primitives)
          (npl ui components)
          (npl ui ds nune)
          (npl ui music netease)
          (npl ui music nune-icons)
          (npl ui music nune-state))
  (begin
    (define (nune-album-card app al-entry tile-size)
      (let* ((al-id   (list-ref al-entry 0))
             (al-name (list-ref al-entry 1))
             (ar-id   (list-ref al-entry 2))
             (ar-name (list-ref al-entry 3))
             (cov-url (list-ref al-entry 4))
             (cnt     (list-ref al-entry 5))
             (cov-sig (nune-get-cover-sig app cov-url))
             (badge   (string-append (number->string cnt) (if (= cnt 1) " TRACK" " TRACKS"))))
        (nune-album-tile tile-size cov-sig al-name ar-name badge
          (lambda () (nune-open-album! app al-id al-name ar-id ar-name cov-url)))))

    (define (nune-artist-card app ar-entry)
      (let ((ar-id   (list-ref ar-entry 0))
            (ar-name (list-ref ar-entry 1))
            (top-al  (list-ref ar-entry 2))
            (cnt     (list-ref ar-entry 3))
            (cov-url (list-ref ar-entry 4)))
        (nune-artist-tile (nune-app-dark-sig app)
          (nune-get-cover-sig app cov-url)
          ar-name
          (string-append (number->string cnt)
                         (if (= cnt 1) " track · " " tracks · ")
                         top-al)
          (lambda () (nune-open-artist! app ar-id ar-name)))))

    ;; Reusable track row across Quickplay, Collection, Favorites & Artist views.
    ;; mode: 'quickplay | 'compact | 'table | 'favorite | 'artist
    (define (nune-track-row app pair-sig mode on-play)
      (let* ((dark-sig (nune-app-dark-sig app))
             (p (untrack (lambda () (signal-get pair-sig))))
             (tr (cdr p))
             (row-h (cond ((eq? mode 'quickplay) 42)
                          ((eq? mode 'compact) 36)
                          ((eq? mode 'favorite) 40)
                          (else 38)))
             (thumb-sz (cond ((eq? mode 'quickplay) 28)
                             ((eq? mode 'compact) 24)
                             (else 26)))
             (hover-dx (if (or (eq? mode 'quickplay) (eq? mode 'compact)) 3.0 4.0))
             (link-sz (if (or (eq? mode 'table) (eq? mode 'favorite)) 12.0 11.0))
             (cov-sig (nune-get-cover-sig app (ncm-track-cover-url tr))))
        `(box (direction row align center justify space-between height ,row-h
               padding ,(if (or (eq? mode 'table) (eq? mode 'favorite)) '(0 12) '(0 10))
               gap ,(if (eq? mode 'compact) 8 12)
               while-hover ((translate-x ,hover-dx))
               transition (,nune-spring-snappy)
               bg ,(lambda () (if (nune-is-current-track? app tr)
                                  (nune-color dark-sig 'surface-hi) 0)))
           ,(pressable
              (lambda (_) (on-play (car (untrack (lambda () (signal-get pair-sig))))))
              (lambda (h _a _f)
                `(box (flex 1 direction row align center
                       gap ,(if (eq? mode 'compact) 8 10) clip #t padding (4 0))
                   ,@(if (eq? mode 'quickplay)
                         `((box (width 3 height 20
                                 bg ,(lambda () (if (nune-is-current-track? app tr) NUNE-MAGENTA 0)))))
                         '())
                   ,@(if (memq mode '(quickplay table artist))
                         `((text (font-size ,(if (eq? mode 'quickplay) 12.0 11.0)
                                  weight 700 wrap none
                                  color ,(lambda ()
                                           (if (and (eq? mode 'quickplay) (nune-is-current-track? app tr))
                                               NUNE-MAGENTA
                                               (nune-color dark-sig 'muted))))
                                 ,(lambda () (format-track-num (car (signal-get pair-sig))))))
                         '())
                   ,@(if (eq? mode 'favorite)
                         `((text (font-size 14.0 weight 700 wrap none color ,NUNE-MAGENTA) "♥"))
                         '())
                   ,(nune-thumb-tile thumb-sz cov-sig (ncm-track-title tr))
                   (text (font-size 13.0
                          weight ,(lambda ()
                                    (if (eq? mode 'compact)
                                        (if (nune-is-current-track? app tr) 700 400)
                                        600))
                          wrap none
                          color ,(lambda ()
                                   (cond
                                     ((nune-is-current-track? app tr) NUNE-MAGENTA)
                                     ((signal-get h) NUNE-ORANGE)
                                     (else (nune-color dark-sig 'text)))))
                         ,(ncm-track-title tr))
                   ,@(nune-fee-badge (ncm-track-fee tr)))))
           ,@(if (eq? mode 'table)
                 `((box (width 200 direction row align center clip #t)
                     ,(nune-link-text dark-sig (ncm-track-artist tr) link-sz
                        (lambda () (nune-color dark-sig 'muted))
                        (lambda () (nune-open-artist! app (ncm-track-artist-id tr) (ncm-track-artist tr)))))
                   (box (width 220 direction row align center clip #t)
                     ,(nune-link-text dark-sig (ncm-track-album tr) link-sz
                        (lambda () (nune-color dark-sig 'muted))
                        (lambda () (nune-open-album! app (ncm-track-album-id tr) (ncm-track-album tr)
                                                     (ncm-track-artist-id tr) (ncm-track-artist tr)
                                                     (ncm-track-cover-url tr))))))
                 (if (eq? mode 'artist)
                     `(,(nune-link-text dark-sig (ncm-track-album tr) link-sz
                          (lambda () (nune-color dark-sig 'muted))
                          (lambda () (nune-open-album! app (ncm-track-album-id tr) (ncm-track-album tr)
                                                       (ncm-track-artist-id tr) (ncm-track-artist tr)
                                                       (ncm-track-cover-url tr)))))
                     `(,(nune-link-text dark-sig (ncm-track-artist tr) link-sz
                          (lambda () (nune-color dark-sig 'muted))
                          (lambda () (nune-open-artist! app (ncm-track-artist-id tr) (ncm-track-artist tr))))
                       ,(nune-link-text dark-sig (ncm-track-album tr) link-sz
                          (lambda () (nune-color dark-sig (if (eq? mode 'compact) 'subtle 'muted)))
                          (lambda () (nune-open-album! app (ncm-track-album-id tr) (ncm-track-album tr)
                                                       (ncm-track-artist-id tr) (ncm-track-artist tr)
                                                       (ncm-track-cover-url tr)))))))
           (box (direction row align center gap 4 flex-shrink 0)
             ,(pressable
                (lambda (_) (nune-toggle-like! app tr))
                (lambda (h _a _f)
                  `(box (width 22 height 22 align center justify center
                         bg ,(lambda () (if (signal-get h) (nune-color dark-sig 'hover) 0)))
                     (text (font-size 13.0 wrap none
                            color ,(lambda ()
                                     (if (nune-track-liked? app (ncm-track-id tr))
                                         NUNE-MAGENTA
                                         (nune-color dark-sig 'subtle))))
                           ,(lambda ()
                              (if (nune-track-liked? app (ncm-track-id tr)) "♥" "♡"))))))
             ,(pressable
                (lambda (_) (signal-set! (nune-app-add-pl-track-sig app) tr))
                (lambda (h _a _f)
                  `(box (width 22 height 22 align center justify center
                         bg ,(lambda () (if (signal-get h) (nune-color dark-sig 'hover) 0)))
                     (text (font-size 14.0 weight 700 wrap none
                            color ,(lambda () (if (signal-get h) NUNE-ORANGE (nune-color dark-sig 'subtle))))
                           "+"))))
             (text (font-size ,link-sz wrap none color ,(lambda () (nune-color dark-sig 'muted)))
                   ,(ncm-format-ms (ncm-track-duration-ms tr)))))))

    ;; ---- View 1: discover / quickplay (Nune Hero + Daily Rec + FM + Charts + Auto-Scroll)
    (define (build-quickplay-view app)
      (let ((dark-sig (nune-app-dark-sig app))
            (live? (nune-app-live-fetch? app))
            (dir (untrack (lambda () (signal-get (nune-app-pivot-dir-sig app))))))
        `(box (flex 1 direction column gap 14 padding (8 32 16 32)
               ,@(nune-enter live? (* 42.0 dir) 0.0 1.0 nune-metro-decel))
           ;; Asymmetric Metro Tile Grid
           (box (flex 1 direction row gap 24 clip #t)
             ;; Left Column: Featured Hero Tile + Daily Rec & Personal FM + Charts
             (box (width 320 flex-shrink 0 direction column gap 12)
               (text (font-size 11.0 weight 700 wrap none
                      color ,(lambda () (nune-color dark-sig 'muted)))
                     "FEATURED · NOW SPINNING")
               ,(pressable
                  (lambda (_)
                    (nune-switch-view! app 'nowplaying)
                    (if (and (<= (nune-app-audio-handle app) 0)
                             (not (untrack (lambda () (signal-get (nune-app-playing-sig app))))))
                        (nune-play-from-list! app
                          (untrack (lambda () (signal-get (nune-app-queue-sig app))))
                          (untrack (lambda () (signal-get (nune-app-current-idx-sig app)))))))
                  (lambda (_h _a _f)
                    `(box (width 320 height 196 direction column justify space-between padding 18
                           bg ,NUNE-ORANGE bg2 ,NUNE-MAGENTA grad-dir 1
                           ,@(nune-enter live? 0.0 14.0 0.96 nune-spring-smooth)
                           while-hover ((scale 1.02) (translate-y -2.0))
                           while-tap ((scale 0.975)))
                       (box (direction row justify space-between align center)
                         (text (font-size 11.0 weight 700 wrap none color #xFFFFFFCC)
                               "NUNE CLOUD STREAM")
                         ,(nune-mini-eq (nune-app-playing-sig app) (nune-app-spectrum-sig app)))
                       (box (direction column gap 4)
                         (text (font-size 26.0 weight 300 wrap none color #xFFFFFFFF)
                               ,(lambda () (ncm-track-title (nune-current-track app))))
                         (text (font-size 13.0 weight 600 wrap none color #xFFFFFFDD)
                               ,(lambda () (string-append (ncm-track-artist (nune-current-track app))
                                                          " · "
                                                          (ncm-track-album (nune-current-track app)))))))))

               ;; Daily Recommend + Personal FM Radar Live Tiles
               (text (font-size 11.0 weight 700 wrap none
                      color ,(lambda () (nune-color dark-sig 'muted)))
                     "FOR YOU · 每日推荐与私人电台")
               (box (direction row gap 8)
                 ,(pressable
                    (lambda (_) (nune-load-daily-rec! app))
                    (lambda (_h _a _f)
                      `(box (width 156 height 68 padding 10 direction column justify space-between
                             bg #xD81B60FF bg2 #x8E24AAFF grad-dir 1
                             while-hover ((scale 1.03) (translate-y -2.0))
                             while-tap ((scale 0.96))
                             transition (,nune-spring-snappy))
                         (box (direction row align center gap 6)
                           ,(lucide-icon 'sparkles 15 #xFFFFFFFF)
                           (text (font-size 13.0 weight 700 wrap none color #xFFFFFFFF) "每日推荐"))
                         (text (font-size 10.0 weight 500 wrap none color #xFFFFFFCC) "DAILY 30"))))
                 ,(pressable
                    (lambda (_) (nune-start-personal-fm! app))
                    (lambda (_h _a _f)
                      `(box (width 156 height 68 padding 10 direction column justify space-between
                             bg #x00897BFF bg2 #x00ACC1FF grad-dir 1
                             while-hover ((scale 1.03) (translate-y -2.0))
                             while-tap ((scale 0.96))
                             transition (,nune-spring-snappy))
                         (box (direction row align center gap 6)
                           ,(lucide-icon 'radio 15 #xFFFFFFFF)
                           (text (font-size 13.0 weight 700 wrap none color #xFFFFFFFF) "私人 FM"))
                         (text (font-size 10.0 weight 500 wrap none color #xFFFFFFCC) "RADAR RADIO")))))

               (text (font-size 11.0 weight 700 wrap none
                      color ,(lambda () (nune-color dark-sig 'muted)))
                     "CHARTS · 排行榜")
               (box (direction row flex-wrap wrap gap 8)
                 ,@(map (lambda (entry)
                          (let ((cid (car entry)) (lbl (cadr entry))
                                (sub (list-ref entry 2)) (col (list-ref entry 3)))
                            (pressable
                              (lambda (_) (nune-load-chart! app cid lbl))
                              (lambda (_h _a _f)
                                `(box (width 156 height 56 padding 10 direction column justify space-between
                                       bg ,col
                                       while-hover ((scale 1.03) (translate-y -2.0))
                                       while-tap ((scale 0.96))
                                       transition (,nune-spring-snappy))
                                   (text (font-size 13.0 weight 700 wrap none color #xFFFFFFFF) ,lbl)
                                   (text (font-size 10.0 weight 500 wrap none color #xFFFFFFCC) ,sub))))))
                        (list (list ncm-chart-hot      "热歌榜" "HOT 60"       #xED008CFF)
                              (list ncm-chart-new      "新歌榜" "NEW RELEASES" #xF36F21FF)
                              (list ncm-chart-soaring  "飙升榜" "SOARING"      #x6A1B9AFF)
                              (list ncm-chart-original "原创榜" "ORIGINAL"     #x0078D4FF)))))

             ;; Right Column: Live Playlist with Auto-Loading Infinite Scroll
             (box (flex 1 direction column gap 10 clip #t)
               (box (height 18 flex-shrink 0 direction row justify space-between align center)
                 (text (font-size 11.0 weight 700 wrap none
                        color ,(lambda () (nune-color dark-sig 'muted)))
                       ,(lambda ()
                          (string-append (signal-get (nune-app-chart-name-sig app))
                                         " · "
                                         (number->string (length (signal-get (nune-app-tracks-sig app))))
                                         " 首")))
                 (text (font-size 11.0 weight 600 wrap none color ,NUNE-MAGENTA)
                       ,(lambda () (signal-get (nune-app-status-sig app)))))
               ,(nune-scroll-box-auto dark-sig
                  (lambda () (max 140.0 (- (nune-body-h) 62.0)))
                  2
                  (lambda () (nune-load-more-tracks! app))
                  (ui-for
                    (make-computed
                      (lambda ()
                        (index-tracks (signal-get (nune-app-tracks-sig app))
                                      (signal-get (nune-app-tracks-limit-sig app)))))
                    (lambda (p) (ncm-track-id (cdr p)))
                    (lambda (pair-sig)
                      (nune-track-row app pair-sig 'quickplay
                        (lambda (idx) (nune-play-track-at! app idx)))))))))))

    ;; ---- View 2: collection (Metro Multi-Mode Library Browser) --------
    (define (build-collection-view app)
      (let* ((dark-sig (nune-app-dark-sig app))
             (tracks-sig (nune-app-tracks-sig app))
             (sel-ar (nune-app-selected-artist app))
             (col-tab (nune-app-col-tab-sig app))
             (unique-artists (make-computed (lambda () (extract-artists (signal-get tracks-sig)))))
             (unique-albums  (make-computed (lambda () (extract-albums (signal-get tracks-sig)))))
             (filtered-tracks
               (make-computed
                 (lambda ()
                   (let ((sel (signal-get sel-ar)))
                     (let loop ((xs (signal-get tracks-sig)) (i 0) (acc '()))
                       (if (null? xs) (reverse acc)
                           (let ((tr (car xs)))
                             (if (or (string=? sel "ALL ARTISTS")
                                     (string=? sel (ncm-track-artist tr)))
                                 (loop (cdr xs) (+ i 1) (cons (cons i tr) acc))
                                 (loop (cdr xs) (+ i 1) acc)))))))))
             (filtered-albums
               (make-computed (lambda () (extract-albums (map cdr (signal-get filtered-tracks))))))
             (favorite-tracks
               (make-computed
                 (lambda ()
                   (let ((liked (signal-get (nune-app-liked-ids-sig app))))
                     (let loop ((xs (signal-get tracks-sig)) (i 0) (acc '()))
                       (if (null? xs) (reverse acc)
                           (let ((tr (car xs)))
                             (if (memv (ncm-track-id tr) liked)
                                 (loop (cdr xs) (+ i 1) (cons (cons i tr) acc))
                                 (loop (cdr xs) (+ i 1) acc)))))))))
             (dir (untrack (lambda () (signal-get (nune-app-pivot-dir-sig app)))))
             (set-tab! (lambda (s) (signal-set! col-tab s))))
        `(box (flex 1 direction column gap 12 padding (6 32 14 32) clip #t
               ,@(nune-enter (nune-app-live-fetch? app) (* 48.0 dir) 0.0 1.0 nune-metro-decel))
           ;; Collection Sub-Navigation Bar
           (box (height 32 flex-shrink 0 direction row align center justify space-between)
             (box (direction row align center gap 8)
               ,(nune-subtab-item dark-sig col-tab 'overview  "ALL · 三栏" set-tab!)
               ,(nune-subtab-item dark-sig col-tab 'artists   "ARTISTS · 艺术家" set-tab!)
               ,(nune-subtab-item dark-sig col-tab 'albums    "ALBUMS · 专辑" set-tab!)
               ,(nune-subtab-item dark-sig col-tab 'songs     "SONGS · 单曲" set-tab!)
               ,(nune-subtab-item dark-sig col-tab 'playlists "PLAYLISTS · 歌单" set-tab!)
               ,(nune-subtab-item dark-sig col-tab 'favorites "FAVORITES · 收藏" set-tab!)
               ,(nune-subtab-item dark-sig col-tab 'followed  "FOLLOWED · 关注" set-tab!))
             (text (font-size 11.0 weight 600 wrap none color ,(lambda () (nune-color dark-sig 'muted)))
                   ,(lambda () (signal-get (nune-app-chart-name-sig app)))))

           ;; Sub-view A: Classic 3-Column Browser
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'overview)))
              (lambda ()
                `(box (flex 1 direction row gap 22 clip #t)
                   ;; Column 1: ARTISTS
                   (box (width 196 flex-shrink 0 direction column gap 8 clip #t)
                     (box (height 20 flex-shrink 0 direction row justify space-between align center)
                       (text (font-size 11.0 weight 700 wrap none color ,(lambda () (nune-color dark-sig 'muted)))
                             "ARTISTS")
                       ,(ui-show (make-computed (lambda () (not (string=? (signal-get sel-ar) "ALL ARTISTS"))))
                          (lambda ()
                            (pressable
                              (lambda (_)
                                (let* ((sel (untrack (lambda () (signal-get sel-ar))))
                                       (ars (untrack (lambda () (signal-get unique-artists))))
                                       (hit (let loop ((xs ars))
                                              (cond ((null? xs) #f)
                                                    ((string=? (list-ref (car xs) 1) sel) (car xs))
                                                    (else (loop (cdr xs)))))))
                                  (nune-open-artist! app (if hit (list-ref hit 0) 0) sel)))
                              (lambda (_h _a _f)
                                `(box (padding (2 6) bg ,NUNE-MAGENTA
                                       while-hover ((scale 1.05))
                                       while-tap ((scale 0.94))
                                       transition (,nune-spring-snappy))
                                   (text (font-size 10.0 weight 700 wrap none color #xFFFFFFFF)
                                         "PROFILE →")))))))
                     ,(nune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 96.0))) 2
                        (pressable
                          (lambda (_) (signal-set! sel-ar "ALL ARTISTS"))
                          (lambda (h _a _f)
                            `(box (height 30 padding (0 8) justify center
                                   bg ,(lambda () (if (signal-get h) (nune-color dark-sig 'hover) 0)))
                               (text (font-size 13.0
                                      weight ,(lambda () (if (string=? (signal-get sel-ar) "ALL ARTISTS") 700 400))
                                      wrap none
                                      color ,(lambda ()
                                               (if (string=? (signal-get sel-ar) "ALL ARTISTS")
                                                   NUNE-MAGENTA
                                                   (nune-color dark-sig 'text))))
                                     "ALL ARTISTS"))))
                        (ui-for unique-artists
                          (lambda (ar) (list-ref ar 1))
                          (lambda (ar-sig)
                            (let* ((ar (untrack (lambda () (signal-get ar-sig))))
                                   (ar-id (list-ref ar 0))
                                   (ar-name (list-ref ar 1)))
                              `(box (height 30 direction row align center justify space-between padding (0 6)
                                     bg ,(lambda ()
                                           (if (string=? (signal-get sel-ar) ar-name)
                                               (nune-color dark-sig 'surface-hi) 0)))
                                 ,(pressable
                                    (lambda (_) (signal-set! sel-ar ar-name))
                                    (lambda (h _a _f)
                                      `(box (flex 1 height 30 justify center clip #t)
                                         (text (font-size 13.0
                                                weight ,(lambda () (if (string=? (signal-get sel-ar) ar-name) 700 400))
                                                wrap none
                                                color ,(lambda ()
                                                         (cond
                                                           ((string=? (signal-get sel-ar) ar-name) NUNE-MAGENTA)
                                                           ((signal-get h) NUNE-ORANGE)
                                                           (else (nune-color dark-sig 'text)))))
                                               ,ar-name))))
                                 ,(pressable
                                    (lambda (_) (nune-open-artist! app ar-id ar-name))
                                    (lambda (h _a _f)
                                      `(box (padding (2 5)
                                             bg ,(lambda () (if (signal-get h) NUNE-MAGENTA 0)))
                                         (text (font-size 11.0 weight 700 wrap none
                                                color ,(lambda () (if (signal-get h) #xFFFFFFFF
                                                                      (nune-color dark-sig 'subtle))))
                                               "→"))))))))))

                   ;; Column 2: ALBUMS
                   (box (width 256 flex-shrink 0 direction column gap 8 clip #t)
                     (box (height 20 flex-shrink 0 justify center)
                       (text (font-size 11.0 weight 700 wrap none color ,(lambda () (nune-color dark-sig 'muted)))
                             "ALBUMS · CLICK TO OPEN"))
                     ,(nune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 96.0))) 0
                        (ui-for
                          (make-computed (lambda () (chunk-rows (signal-get filtered-albums) 2)))
                          (lambda (row) (map (lambda (x) (list-ref x 1)) row))
                          (lambda (row-sig)
                            (let ((row (untrack (lambda () (signal-get row-sig)))))
                              `(box (direction row flex-shrink 0 gap 10 margin (0 0 10 0))
                                 ,@(map (lambda (al) (nune-album-card app al 116)) row)))))))

                   ;; Column 3: SONGS (auto-paging on scroll)
                   (box (flex 1 direction column gap 8 clip #t)
                     (box (height 20 flex-shrink 0 justify center)
                       (text (font-size 11.0 weight 700 wrap none color ,(lambda () (nune-color dark-sig 'muted)))
                             "SONGS"))
                     ,(nune-scroll-box-auto dark-sig
                        (lambda () (max 140.0 (- (nune-body-h) 96.0)))
                        2
                        (lambda () (nune-load-more-tracks! app))
                        (ui-for
                          (make-computed
                            (lambda ()
                              (let ((lim (signal-get (nune-app-tracks-limit-sig app)))
                                    (xs (signal-get filtered-tracks)))
                                (let loop ((ys xs) (k lim) (acc '()))
                                  (if (or (null? ys) (<= k 0)) (reverse acc)
                                      (loop (cdr ys) (- k 1) (cons (car ys) acc)))))))
                          (lambda (p) (ncm-track-id (cdr p)))
                          (lambda (pair-sig)
                            (nune-track-row app pair-sig 'compact
                              (lambda (idx) (nune-play-track-at! app idx))))))))))

           ;; Sub-view B: ARTISTS Grid
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'artists)))
              (lambda ()
                (nune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 68.0))) 0
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get unique-artists) 5)))
                    (lambda (row) (map (lambda (x) (list-ref x 1)) row))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 12 margin (0 0 12 0))
                           ,@(map (lambda (ar) (nune-artist-card app ar)) row))))))))

           ;; Sub-view C: ALBUMS Wall
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'albums)))
              (lambda ()
                (nune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 68.0))) 0
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get unique-albums) 6)))
                    (lambda (row) (map (lambda (x) (list-ref x 1)) row))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 14 margin (0 0 14 0))
                           ,@(map (lambda (al) (nune-album-card app al 172)) row))))))))

           ;; Sub-view D: SONGS (Responsive 1-Col / 2-Col Wide Metro Table + Auto-Scroll)
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'songs)))
              (lambda ()
                (let ((wide-sig (make-computed
                                  (lambda () (>= (vector-ref (signal-get window-size-signal) 0) 1360.0)))))
                  (nune-scroll-box-auto dark-sig
                    (lambda () (max 140.0 (- (nune-body-h) 68.0)))
                    2
                    (lambda () (nune-load-more-tracks! app))
                    (ui-show (make-computed (lambda () (not (signal-get wide-sig))))
                      (lambda ()
                        `(box (direction column gap 2)
                           ,(ui-for
                              (make-computed
                                (lambda ()
                                  (index-tracks (signal-get tracks-sig)
                                                (signal-get (nune-app-tracks-limit-sig app)))))
                              (lambda (p) (ncm-track-id (cdr p)))
                              (lambda (pair-sig)
                                (nune-track-row app pair-sig 'table
                                  (lambda (idx) (nune-play-track-at! app idx))))))))
                    (ui-show wide-sig
                      (lambda ()
                        `(box (direction column gap 4)
                           ,(ui-for
                              (make-computed
                                (lambda ()
                                  (chunk-rows
                                    (index-tracks (signal-get tracks-sig)
                                                  (signal-get (nune-app-tracks-limit-sig app)))
                                    2)))
                              (lambda (row) (map (lambda (pr) (ncm-track-id (cdr pr))) row))
                              (lambda (row-sig)
                                (let ((row (untrack (lambda () (signal-get row-sig))))
                                      (col-w (lambda ()
                                               (max 320.0
                                                    (floor (/ (- (vector-ref (signal-get window-size-signal) 0) 104.0) 2.0))))))
                                  `(box (direction row flex-shrink 0 gap 24)
                                     ,@(map (lambda (pr)
                                              `(box (width ,col-w flex-shrink 0 clip #t)
                                                 ,(nune-track-row app (make-signal pr) 'compact
                                                    (lambda (idx) (nune-play-track-at! app idx)))))
                                            row))))))))))))

           ;; Sub-view E: PLAYLISTS (Personal & Subscribed NetEase Playlists)
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'playlists)))
              (lambda ()
                (nune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 68.0))) 0
                  (ui-show (make-computed (lambda () (null? (signal-get (nune-app-user-playlists-sig app)))))
                    (lambda ()
                      `(box (padding (24 8))
                         (text (font-size 13.0 color ,(lambda () (nune-color dark-sig 'muted)))
                               "登录网易云账号后，将自动同步你的个人歌单与收藏歌单"))))
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get (nune-app-user-playlists-sig app)) 5)))
                    (lambda (row) (map (lambda (x) (list-ref x 0)) row))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 14 margin (0 0 14 0))
                           ,@(map (lambda (pl)
                                    (let ((pid (list-ref pl 0))
                                          (nm  (list-ref pl 1))
                                          (cov (list-ref pl 2))
                                          (cnt (list-ref pl 3)))
                                      (nune-album-tile 176 (nune-get-cover-sig app cov) nm
                                        "个人歌单"
                                        (string-append (number->string cnt) " TRACKS")
                                        (lambda () (nune-open-playlist! app pid nm)))))
                                  row))))))))

           ;; Sub-view F: FAVORITES
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'favorites)))
              (lambda ()
                (nune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 68.0))) 4
                  (ui-for favorite-tracks
                    (lambda (p) (ncm-track-id (cdr p)))
                    (lambda (pair-sig)
                      (nune-track-row app pair-sig 'favorite
                        (lambda (idx) (nune-play-track-at! app idx))))))))

           ;; Sub-view G: FOLLOWED (Followed Artists + Saved Albums)
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'followed)))
              (lambda ()
                (nune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 68.0))) 14
                  `(text (font-size 11.0 weight 700 wrap none color ,(lambda () (nune-color dark-sig 'muted)))
                         "FOLLOWED ARTISTS · 关注的艺人")
                  (ui-show (make-computed (lambda () (null? (signal-get (nune-app-sub-artists-sig app)))))
                    (lambda ()
                      `(text (font-size 12.0 color ,(lambda () (nune-color dark-sig 'muted)))
                             "登录后显示你关注的网易云艺人")))
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get (nune-app-sub-artists-sig app)) 5)))
                    (lambda (row) (map (lambda (x) (list-ref x 0)) row))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 12)
                           ,@(map (lambda (ar) (nune-artist-card app ar)) row)))))
                  `(text (font-size 11.0 weight 700 wrap none color ,(lambda () (nune-color dark-sig 'muted)))
                         "SAVED ALBUMS · 收藏的专辑")
                  (ui-show (make-computed (lambda () (null? (signal-get (nune-app-sub-albums-sig app)))))
                    (lambda ()
                      `(text (font-size 12.0 color ,(lambda () (nune-color dark-sig 'muted)))
                             "登录后显示你收藏的专辑")))
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get (nune-app-sub-albums-sig app)) 5)))
                    (lambda (row) (map (lambda (x) (list-ref x 0)) row))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 14)
                           ,@(map (lambda (al) (nune-album-card app al 168)) row)))))))))))))
