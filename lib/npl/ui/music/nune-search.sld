; (npl ui music nune-search) — Dedicated Zune / Metro Search Tab with Auto-Paging & 2-Column Wide Layout.
(define-library (npl ui music nune-search)
  (export build-search-view)
  (import (scheme base)
          (npl ui)
          (npl ui signal)
          (npl ui primitives)
          (npl ui components)
          (npl ui text-edit)
          (npl ui ds zune)
          (npl ui music netease)
          (npl ui music nune-icons)
          (npl ui music nune-state)
          (npl ui music nune-browse))
  (begin
    (define HOT-QUERIES
      '("周杰伦" "陈奕迅" "林俊杰" "王菲" "陶喆" "邓紫棋" "赵雷" "纯音乐" "Lo-Fi"))

    (define (build-search-view app)
      (let* ((dark-sig (nune-app-dark-sig app))
             (live? (nune-app-live-fetch? app))
             (dir (untrack (lambda () (signal-get (nune-app-pivot-dir-sig app)))))
             (res-sig (nune-app-search-tracks-sig app))
             (wide-sig (make-computed
                         (lambda () (>= (vector-ref (signal-get window-size-signal) 0) 1360.0)))))
        `(box (flex 1 direction column gap 16 padding (10 36 16 36) clip #t
               ,@(zune-enter live? (* 42.0 dir) 0.0 1.0 zune-metro-decel))
           ;; Big Metro Search Input Row
           (box (height 44 flex-shrink 0 direction row align center gap 12)
             (box (flex 1 max-width 560 height 42 direction row align center gap 10 padding (0 14)
                   bg ,(lambda () (zune-color dark-sig 'surface))
                   border-width 1.0 border-color ,(lambda () (zune-color dark-sig 'border)))
               ,(lucide-icon 'search 18 (lambda () (zune-color dark-sig 'muted)))
               (box (flex 1)
                 ,(ui-text-input (nune-app-search-buf app) "搜索歌曲、艺人、专辑..." #t)))
             ,(zune-primary-button "SEARCH" 42 (lambda () (nune-run-search! app)))
             (text (font-size 11.5 weight 600 wrap none
                    color ,(lambda () (zune-color dark-sig 'muted)))
                   ,(lambda ()
                      (if (signal-get (nune-app-search-loading-sig app))
                          "Searching..."
                          (let ((q (signal-get (nune-app-search-query-sig app)))
                                (n (length (signal-get res-sig))))
                            (if (> (string-length q) 0)
                                (string-append "“" q "” · " (number->string n) " 首（向下滚动自动加载）")
                                "输入关键词或点击下方热门搜索"))))))

           ;; Hot Search Metro Chips
           (box (direction row flex-wrap wrap gap 8 flex-shrink 0)
             ,@(map (lambda (kw)
                      (pressable
                        (lambda (_)
                          (text-buffer-set! (nune-app-search-buf app) kw)
                          (nune-run-search! app kw))
                        (lambda (h _a _f)
                          `(box (height 28 padding (0 12) align center justify center
                                 bg ,(lambda () (if (signal-get h) ZUNE-MAGENTA (zune-color dark-sig 'surface)))
                                 border-width 1.0 border-color ,(lambda () (zune-color dark-sig 'border))
                                 while-hover ((scale 1.03))
                                 transition (,zune-spring-snappy))
                             (text (font-size 11.5 weight 600 wrap none
                                    color ,(lambda () (if (signal-get h) #xFFFFFFFF (zune-color dark-sig 'text))))
                                   ,kw)))))
                    HOT-QUERIES))

           ;; Search Results (Auto-Paging + Responsive 2-Column on Wide Screens)
           ,(zune-scroll-box-auto dark-sig
              (lambda () (max 160.0 (- (nune-body-h) 124.0)))
              2
              (lambda () (nune-load-more-search! app))
              (ui-show (make-computed (lambda () (null? (signal-get res-sig))))
                (lambda ()
                  `(box (padding (32 8))
                     (text (font-size 14.0 color ,(lambda () (zune-color dark-sig 'muted)))
                           "在上方输入歌曲名或歌手，体验 Zune 风格全屏搜索"))))
              ;; 1-Column Mode (< 1360px)
              (ui-show (make-computed (lambda () (and (pair? (signal-get res-sig))
                                                      (not (signal-get wide-sig)))))
                (lambda ()
                  `(box (direction column gap 2)
                     ,(ui-for
                        (make-computed (lambda () (index-tracks (signal-get res-sig) #f)))
                        (lambda (p) (ncm-track-id (cdr p)))
                        (lambda (pair-sig)
                          (nune-track-row app pair-sig 'table
                            (lambda (idx)
                              (nune-play-from-list! app
                                (untrack (lambda () (signal-get res-sig)))
                                idx
                                (string-append "SEARCH · "
                                  (untrack (lambda () (signal-get (nune-app-search-query-sig app)))))))))))))
              ;; 2-Column Wide Desktop Mode (>= 1360px)
              (ui-show (make-computed (lambda () (and (pair? (signal-get res-sig))
                                                      (signal-get wide-sig))))
                (lambda ()
                  `(box (direction column gap 4)
                     ,(ui-for
                        (make-computed (lambda () (chunk-rows (index-tracks (signal-get res-sig) #f) 2)))
                        (lambda (row) (map (lambda (pr) (ncm-track-id (cdr pr))) row))
                        (lambda (row-sig)
                          (let ((row (untrack (lambda () (signal-get row-sig))))
                                (col-w (lambda ()
                                         (max 320.0
                                              (floor (/ (- (vector-ref (signal-get window-size-signal) 0) 112.0) 2.0))))))
                            `(box (direction row flex-shrink 0 gap 24)
                               ,@(map (lambda (pr)
                                        `(box (width ,col-w flex-shrink 0 clip #t)
                                           ,(nune-track-row app (make-signal pr) 'compact
                                              (lambda (idx)
                                                (nune-play-from-list! app
                                                  (untrack (lambda () (signal-get res-sig)))
                                                  idx
                                                  (string-append "SEARCH · "
                                                    (untrack (lambda () (signal-get (nune-app-search-query-sig app))))))))))
                                      row))))))))))))
))
