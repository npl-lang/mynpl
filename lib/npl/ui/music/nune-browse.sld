; (npl ui music nune-browse) — Quickplay & Collection Library Views for Nune.
(define-library (npl ui music nune-browse)
  (export nune-album-card nune-artist-card nune-track-row
          build-quickplay-view build-collection-view)
  (import (scheme base)
          (npl ui)
          (npl ui signal)
          (npl ui primitives)
          (npl ui components)
          (npl ui ds zune)
          (npl ui music netease)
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
        (zune-album-tile tile-size cov-sig al-name ar-name badge
          (lambda () (nune-open-album! app al-id al-name ar-id ar-name cov-url)))))

    (define (nune-artist-card app ar-entry)
      (let ((ar-id   (list-ref ar-entry 0))
            (ar-name (list-ref ar-entry 1))
            (top-al  (list-ref ar-entry 2))
            (cnt     (list-ref ar-entry 3))
            (cov-url (list-ref ar-entry 4)))
        (zune-artist-tile (nune-app-dark-sig app)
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
               transition (,zune-spring-snappy)
               bg ,(lambda () (if (nune-is-current-track? app tr)
                                  (zune-color dark-sig 'surface-hi) 0)))
           ,(pressable
              (lambda (_) (on-play (car (untrack (lambda () (signal-get pair-sig))))))
              (lambda (h _a _f)
                `(box (flex 1 direction row align center
                       gap ,(if (eq? mode 'compact) 8 10) clip #t padding (4 0))
                   ,@(if (eq? mode 'quickplay)
                         `((box (width 3 height 20
                                 bg ,(lambda () (if (nune-is-current-track? app tr) ZUNE-MAGENTA 0)))))
                         '())
                   ,@(if (memq mode '(quickplay table artist))
                         `((text (font-size ,(if (eq? mode 'quickplay) 12.0 11.0)
                                  weight 700 wrap none
                                  color ,(lambda ()
                                           (if (and (eq? mode 'quickplay) (nune-is-current-track? app tr))
                                               ZUNE-MAGENTA
                                               (zune-color dark-sig 'muted))))
                                 ,(lambda () (format-track-num (car (signal-get pair-sig))))))
                         '())
                   ,@(if (eq? mode 'favorite)
                         `((text (font-size 14.0 weight 700 wrap none color ,ZUNE-MAGENTA) "♥"))
                         '())
                   ,(zune-thumb-tile thumb-sz cov-sig (ncm-track-title tr))
                   (text (font-size 13.0
                          weight ,(lambda ()
                                    (if (eq? mode 'compact)
                                        (if (nune-is-current-track? app tr) 700 400)
                                        600))
                          wrap none
                          color ,(lambda ()
                                   (cond
                                     ((nune-is-current-track? app tr) ZUNE-MAGENTA)
                                     ((signal-get h) ZUNE-ORANGE)
                                     (else (zune-color dark-sig 'text)))))
                         ,(ncm-track-title tr)))))
           ,@(if (eq? mode 'table)
                 `((box (width 200 direction row align center clip #t)
                     ,(zune-link-text dark-sig (ncm-track-artist tr) link-sz
                        (lambda () (zune-color dark-sig 'muted))
                        (lambda () (nune-open-artist! app (ncm-track-artist-id tr) (ncm-track-artist tr)))))
                   (box (width 220 direction row align center clip #t)
                     ,(zune-link-text dark-sig (ncm-track-album tr) link-sz
                        (lambda () (zune-color dark-sig 'muted))
                        (lambda () (nune-open-album! app (ncm-track-album-id tr) (ncm-track-album tr)
                                                     (ncm-track-artist-id tr) (ncm-track-artist tr)
                                                     (ncm-track-cover-url tr))))))
                 (if (eq? mode 'artist)
                     `(,(zune-link-text dark-sig (ncm-track-album tr) link-sz
                          (lambda () (zune-color dark-sig 'muted))
                          (lambda () (nune-open-album! app (ncm-track-album-id tr) (ncm-track-album tr)
                                                       (ncm-track-artist-id tr) (ncm-track-artist tr)
                                                       (ncm-track-cover-url tr)))))
                     `(,(zune-link-text dark-sig (ncm-track-artist tr) link-sz
                          (lambda () (zune-color dark-sig 'muted))
                          (lambda () (nune-open-artist! app (ncm-track-artist-id tr) (ncm-track-artist tr))))
                       ,(zune-link-text dark-sig (ncm-track-album tr) link-sz
                          (lambda () (zune-color dark-sig (if (eq? mode 'compact) 'subtle 'muted)))
                          (lambda () (nune-open-album! app (ncm-track-album-id tr) (ncm-track-album tr)
                                                       (ncm-track-artist-id tr) (ncm-track-artist tr)
                                                       (ncm-track-cover-url tr)))))))
           (text (font-size ,link-sz wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                 ,(ncm-format-ms (ncm-track-duration-ms tr))))))

    ;; ---- View 1: quickplay (Metro Tile Wall + Search + Top Tracks) ----
    (define (build-quickplay-view app)
      (let ((dark-sig (nune-app-dark-sig app))
            (live? (nune-app-live-fetch? app))
            (dir (untrack (lambda () (signal-get (nune-app-pivot-dir-sig app))))))
        `(box (flex 1 direction column gap 20 padding (8 32 16 32)
               ,@(zune-enter live? (* 42.0 dir) 0.0 1.0 zune-metro-decel))
           ;; Top Search & Status Bar
           (box (height 36 flex-shrink 0 direction row align center gap 12)
             (box (width 360 height 36 direction row align center padding (0 10)
                   bg ,(lambda () (zune-color dark-sig 'surface))
                   border-width 1.0 border-color ,(lambda () (zune-color dark-sig 'border)))
               ,(ui-icon 9 14 (lambda () (zune-color dark-sig 'muted)))
               (box (flex 1)
                 ,(ui-text-input (nune-app-search-buf app) "search artists, albums, songs..." #t)))
             ,(zune-primary-button "SEARCH" 36 (lambda () (nune-run-search! app)))
             (box (flex 1))
             (text (font-size 11.0 weight 600 wrap none
                    color ,(lambda () (zune-color dark-sig 'muted)))
                   ,(lambda () (signal-get (nune-app-status-sig app)))))

           ;; Asymmetric Metro Tile Grid
           (box (flex 1 direction row gap 24 clip #t)
             ;; Left Column: Featured Hero Tile + Charts
             (box (width 320 direction column gap 12)
               (text (font-size 11.0 weight 700 wrap none
                      color ,(lambda () (zune-color dark-sig 'muted)))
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
                    `(box (width 320 height 220 direction column justify space-between padding 20
                           bg ,ZUNE-ORANGE bg2 ,ZUNE-MAGENTA grad-dir 1
                           ,@(zune-enter live? 0.0 14.0 0.96 zune-spring-smooth)
                           while-hover ((scale 1.02) (translate-y -2.0))
                           while-tap ((scale 0.975)))
                       (box (direction row justify space-between align center)
                         (text (font-size 11.0 weight 700 wrap none color #xFFFFFFCC)
                               "NUNE CLOUD STREAM")
                         ,(zune-mini-eq (nune-app-playing-sig app) (nune-app-spectrum-sig app)))
                       (box (direction column gap 4)
                         (text (font-size 28.0 weight 300 wrap none color #xFFFFFFFF)
                               ,(lambda () (ncm-track-title (nune-current-track app))))
                         (text (font-size 14.0 weight 600 wrap none color #xFFFFFFDD)
                               ,(lambda () (string-append (ncm-track-artist (nune-current-track app))
                                                          " · "
                                                          (ncm-track-album (nune-current-track app)))))))))
               (text (font-size 11.0 weight 700 wrap none
                      color ,(lambda () (zune-color dark-sig 'muted)))
                     "CHARTS · 排行榜")
               (box (direction row flex-wrap wrap gap 8)
                 ,@(map (lambda (entry)
                          (let ((cid (car entry)) (lbl (cadr entry))
                                (sub (list-ref entry 2)) (col (list-ref entry 3)))
                            (pressable
                              (lambda (_) (nune-load-chart! app cid lbl))
                              (lambda (_h _a _f)
                                `(box (width 156 height 66 padding 10 direction column justify space-between
                                       bg ,col
                                       while-hover ((scale 1.03) (translate-y -2.0))
                                       while-tap ((scale 0.96))
                                       transition (,zune-spring-snappy))
                                   (text (font-size 13.0 weight 700 wrap none color #xFFFFFFFF) ,lbl)
                                   (text (font-size 10.0 weight 500 wrap none color #xFFFFFFCC) ,sub))))))
                        (list (list ncm-chart-hot      "热歌榜" "HOT 50"       #xED008CFF)
                              (list ncm-chart-new      "新歌榜" "NEW RELEASES" #xF36F21FF)
                              (list ncm-chart-soaring  "飙升榜" "SOARING"      #x6A1B9AFF)
                              (list ncm-chart-original "原创榜" "ORIGINAL"     #x0078D4FF)))))

             ;; Right Column: Live Playlist
             (box (flex 1 direction column gap 10 clip #t)
               (box (height 18 flex-shrink 0 direction row justify space-between align center)
                 (text (font-size 11.0 weight 700 wrap none
                        color ,(lambda () (zune-color dark-sig 'muted)))
                       ,(lambda () (signal-get (nune-app-chart-name-sig app))))
                 (text (font-size 11.0 weight 600 wrap none color ,ZUNE-MAGENTA)
                       "CLICK TRACK TO PLAY · ARTIST / ALBUM TO EXPLORE"))
               ,(zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 114.0))) 2
                  (ui-for
                    (make-computed (lambda () (index-tracks (signal-get (nune-app-tracks-sig app)) 15)))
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
               ,@(zune-enter (nune-app-live-fetch? app) (* 48.0 dir) 0.0 1.0 zune-metro-decel))
           ;; Collection Sub-Navigation Bar
           (box (height 32 flex-shrink 0 direction row align center justify space-between)
             (box (direction row align center gap 8)
               ,(zune-subtab-item dark-sig col-tab 'overview  "ALL · 三栏" set-tab!)
               ,(zune-subtab-item dark-sig col-tab 'artists   "ARTISTS · 艺术家" set-tab!)
               ,(zune-subtab-item dark-sig col-tab 'albums    "ALBUMS · 专辑" set-tab!)
               ,(zune-subtab-item dark-sig col-tab 'songs     "SONGS · 单曲" set-tab!)
               ,(zune-subtab-item dark-sig col-tab 'favorites "FAVORITES · 收藏" set-tab!))
             (text (font-size 11.0 weight 600 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                   ,(lambda () (signal-get (nune-app-chart-name-sig app)))))

           ;; Sub-view A: Classic 3-Column Browser
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'overview)))
              (lambda ()
                `(box (flex 1 direction row gap 22 clip #t)
                   ;; Column 1: ARTISTS
                   (box (width 196 flex-shrink 0 direction column gap 8 clip #t)
                     (box (height 20 flex-shrink 0 direction row justify space-between align center)
                       (text (font-size 11.0 weight 700 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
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
                                `(box (padding (2 6) bg ,ZUNE-MAGENTA
                                       while-hover ((scale 1.05))
                                       while-tap ((scale 0.94))
                                       transition (,zune-spring-snappy))
                                   (text (font-size 10.0 weight 700 wrap none color #xFFFFFFFF)
                                         "PROFILE →")))))))
                     ,(zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 96.0))) 2
                        (pressable
                          (lambda (_) (signal-set! sel-ar "ALL ARTISTS"))
                          (lambda (h _a _f)
                            `(box (height 30 padding (0 8) justify center
                                   bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0)))
                               (text (font-size 13.0
                                      weight ,(lambda () (if (string=? (signal-get sel-ar) "ALL ARTISTS") 700 400))
                                      wrap none
                                      color ,(lambda ()
                                               (if (string=? (signal-get sel-ar) "ALL ARTISTS")
                                                   ZUNE-MAGENTA
                                                   (zune-color dark-sig 'text))))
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
                                               (zune-color dark-sig 'surface-hi) 0)))
                                 ,(pressable
                                    (lambda (_) (signal-set! sel-ar ar-name))
                                    (lambda (h _a _f)
                                      `(box (flex 1 height 30 justify center clip #t)
                                         (text (font-size 13.0
                                                weight ,(lambda () (if (string=? (signal-get sel-ar) ar-name) 700 400))
                                                wrap none
                                                color ,(lambda ()
                                                         (cond
                                                           ((string=? (signal-get sel-ar) ar-name) ZUNE-MAGENTA)
                                                           ((signal-get h) ZUNE-ORANGE)
                                                           (else (zune-color dark-sig 'text)))))
                                               ,ar-name))))
                                 ,(pressable
                                    (lambda (_) (nune-open-artist! app ar-id ar-name))
                                    (lambda (h _a _f)
                                      `(box (padding (2 5)
                                             bg ,(lambda () (if (signal-get h) ZUNE-MAGENTA 0)))
                                         (text (font-size 11.0 weight 700 wrap none
                                                color ,(lambda () (if (signal-get h) #xFFFFFFFF
                                                                      (zune-color dark-sig 'subtle))))
                                               "→"))))))))))

                   ;; Column 2: ALBUMS
                   (box (width 256 flex-shrink 0 direction column gap 8 clip #t)
                     (box (height 20 flex-shrink 0 justify center)
                       (text (font-size 11.0 weight 700 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                             "ALBUMS · CLICK TO OPEN"))
                     ,(zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 96.0))) 0
                        (ui-for
                          (make-computed (lambda () (chunk-rows (signal-get filtered-albums) 2)))
                          (lambda (row) (list-ref (car row) 1))
                          (lambda (row-sig)
                            (let ((row (untrack (lambda () (signal-get row-sig)))))
                              `(box (direction row flex-shrink 0 gap 10 margin (0 0 10 0))
                                 ,@(map (lambda (al) (nune-album-card app al 116)) row)))))))

                   ;; Column 3: SONGS
                   (box (flex 1 direction column gap 8 clip #t)
                     (box (height 20 flex-shrink 0 justify center)
                       (text (font-size 11.0 weight 700 wrap none color ,(lambda () (zune-color dark-sig 'muted)))
                             "SONGS"))
                     ,(zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 96.0))) 2
                        (ui-for filtered-tracks
                          (lambda (p) (ncm-track-id (cdr p)))
                          (lambda (pair-sig)
                            (nune-track-row app pair-sig 'compact
                              (lambda (idx) (nune-play-track-at! app idx))))))))))

           ;; Sub-view B: ARTISTS Grid
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'artists)))
              (lambda ()
                (zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 68.0))) 0
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get unique-artists) 5)))
                    (lambda (row) (list-ref (car row) 1))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 12 margin (0 0 12 0))
                           ,@(map (lambda (ar) (nune-artist-card app ar)) row))))))))

           ;; Sub-view C: ALBUMS Wall
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'albums)))
              (lambda ()
                (zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 68.0))) 0
                  (ui-for
                    (make-computed (lambda () (chunk-rows (signal-get unique-albums) 6)))
                    (lambda (row) (list-ref (car row) 1))
                    (lambda (row-sig)
                      (let ((row (untrack (lambda () (signal-get row-sig)))))
                        `(box (direction row flex-shrink 0 gap 14 margin (0 0 14 0))
                           ,@(map (lambda (al) (nune-album-card app al 172)) row))))))))

           ;; Sub-view D: SONGS Full Table
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'songs)))
              (lambda ()
                (zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 68.0))) 2
                  (ui-for
                    (make-computed (lambda () (index-tracks (signal-get tracks-sig) #f)))
                    (lambda (p) (ncm-track-id (cdr p)))
                    (lambda (pair-sig)
                      (nune-track-row app pair-sig 'table
                        (lambda (idx) (nune-play-track-at! app idx))))))))

           ;; Sub-view E: FAVORITES
           ,(ui-show (make-computed (lambda () (eq? (signal-get col-tab) 'favorites)))
              (lambda ()
                (zune-scroll-box dark-sig (lambda () (max 140.0 (- (nune-body-h) 68.0))) 4
                  (ui-for favorite-tracks
                    (lambda (p) (ncm-track-id (cdr p)))
                    (lambda (pair-sig)
                      (nune-track-row app pair-sig 'favorite
                        (lambda (idx) (nune-play-track-at! app idx)))))))))))))
