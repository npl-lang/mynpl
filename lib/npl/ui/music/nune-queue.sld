; (npl ui music nune-queue) — Zune-Style Play Queue Drawer & Add-to-Playlist Modal.
(define-library (npl ui music nune-queue)
  (export build-nune-queue-drawer build-nune-add-playlist-modal)
  (import (scheme base)
          (npl ui)
          (npl ui signal)
          (npl ui primitives)
          (npl ui ds zune)
          (npl ui music netease)
          (npl ui music nune-icons)
          (npl ui music nune-state))
  (begin
    ;; ---- Zune-Style Right Slide-Over Play Queue Drawer ----------------
    (define (build-nune-queue-drawer app)
      (let ((dark-sig (nune-app-dark-sig app))
            (open-sig (nune-app-queue-open-sig app))
            (q-sig (nune-app-queue-sig app)))
        `(box (position absolute pos-x 0 pos-y 0 width 0 height 0)
           ,(ui-show open-sig
              (lambda ()
                (let* ((ws (untrack (lambda () (signal-get window-size-signal))))
                       (ww (let ((v (vector-ref ws 0))) (if (> v 0.0) v 1180.0)))
                       (wh (let ((v (vector-ref ws 1))) (if (> v 0.0) v 720.0)))
                       (dw (min 400.0 (max 330.0 (* ww 0.34))))
                       (dh (max 300.0 (- wh 78.0))))
                  (portal (- ww dw) 0 dw dh
                    `(box (flex 1 direction column
                           bg ,(lambda () (zune-color dark-sig 'surface))
                           border-width 1.0 border-color ,(lambda () (zune-color dark-sig 'border))
                           shadow-color #x000000BB shadow-blur 26.0)
                       ;; Header
                       (box (height 64 flex-shrink 0 direction row align center justify space-between
                             padding (14 18 10 18) border-width 1.0
                             border-color ,(lambda () (zune-color dark-sig 'border)))
                         (box (direction column gap 3)
                           (text (font-size 18.0 weight 300 wrap none
                                  color ,(lambda () (zune-color dark-sig 'text)))
                                 "now playing queue")
                           (text (font-size 11.0 weight 600 wrap none color ,ZUNE-ORANGE)
                                 ,(lambda ()
                                    (string-append (signal-get (nune-app-queue-name-sig app))
                                                   " · "
                                                   (number->string (length (signal-get q-sig)))
                                                   " tracks"))))
                         (box (direction row align center gap 8)
                           ,(pressable (lambda (_) (signal-set! open-sig #f))
                              (lambda (h _a _f)
                                `(box (width 28 height 28 align center justify center
                                       bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0)))
                                   ,(lucide-icon 'x 16 (lambda () (zune-color dark-sig 'muted))))))))
                       ;; Queue Track List
                       ,(zune-scroll-box dark-sig (lambda () (max 160.0 (- dh 70.0))) 1
                          (ui-for
                            (make-computed (lambda () (index-tracks (signal-get q-sig) #f)))
                            (lambda (p) (string-append (number->string (car p)) ":" (number->string (ncm-track-id (cdr p)))))
                            (lambda (pair-sig)
                              (let* ((p (untrack (lambda () (signal-get pair-sig))))
                                     (idx (car p))
                                     (tr (cdr p)))
                                `(box (height 44 flex-shrink 0 direction row align center justify space-between
                                       padding (0 14) gap 8
                                       bg ,(lambda ()
                                             (if (= idx (signal-get (nune-app-current-idx-sig app)))
                                                 (zune-color dark-sig 'surface-hi) 0)))
                                   ,(pressable
                                      (lambda (_)
                                        (nune-play-from-list! app
                                          (untrack (lambda () (signal-get q-sig)))
                                          idx
                                          (untrack (lambda () (signal-get (nune-app-queue-name-sig app))))))
                                      (lambda (h _a _f)
                                        `(box (flex 1 direction row align center gap 10 clip #t)
                                           (text (font-size 11.0 font-family mono weight 700 wrap none
                                                  color ,(lambda ()
                                                           (if (= idx (signal-get (nune-app-current-idx-sig app)))
                                                               ZUNE-MAGENTA
                                                               (zune-color dark-sig 'muted))))
                                                 ,(format-track-num idx))
                                           (box (flex 1 direction column gap 1 clip #t)
                                             (text (font-size 13.0
                                                    weight ,(lambda () (if (= idx (signal-get (nune-app-current-idx-sig app))) 700 500))
                                                    wrap none
                                                    color ,(lambda ()
                                                             (cond
                                                               ((= idx (signal-get (nune-app-current-idx-sig app))) ZUNE-MAGENTA)
                                                               ((signal-get h) ZUNE-ORANGE)
                                                               (else (zune-color dark-sig 'text)))))
                                                   ,(ncm-track-title tr))
                                             (text (font-size 11.0 wrap none
                                                    color ,(lambda () (zune-color dark-sig 'muted)))
                                                   ,(ncm-track-artist tr))))))
                                   ,(pressable
                                      (lambda (_) (nune-remove-from-queue! app idx))
                                      (lambda (h _a _f)
                                        `(box (width 24 height 24 align center justify center
                                               bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0)))
                                           ,(lucide-icon 'x 12 (lambda () (zune-color dark-sig 'muted)))))))))))))))))))

    ;; ---- Add-to-Playlist Modal ----------------------------------------
    (define (build-nune-add-playlist-modal app)
      (let ((dark-sig (nune-app-dark-sig app))
            (target-sig (nune-app-add-pl-track-sig app))
            (pls-sig (nune-app-user-playlists-sig app)))
        `(box (position absolute pos-x 0 pos-y 0 width 0 height 0)
           ,(ui-show (make-computed (lambda () (and (signal-get target-sig) #t)))
              (lambda ()
                (let* ((ws (untrack (lambda () (signal-get window-size-signal))))
                       (ww (let ((v (vector-ref ws 0))) (if (> v 0.0) v 1180.0)))
                       (wh (let ((v (vector-ref ws 1))) (if (> v 0.0) v 720.0)))
                       (tr (untrack (lambda () (signal-get target-sig)))))
                  (portal 0 0 ww wh
                    `(box (flex 1 align center justify center bg #x000000A8)
                       (box (width 380 direction column gap 12 padding 22
                             bg ,(lambda () (zune-color dark-sig 'surface))
                             border-width 1.0 border-color ,(lambda () (zune-color dark-sig 'border))
                             shadow-color #x000000CC shadow-blur 28.0)
                         (box (direction row align center justify space-between)
                           (text (font-size 16.0 weight 700 wrap none
                                  color ,(lambda () (zune-color dark-sig 'text)))
                                 "添加到歌单")
                           ,(pressable (lambda (_) (signal-set! target-sig #f))
                              (lambda (h _a _f)
                                `(box (width 26 height 26 align center justify center
                                       bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0)))
                                   ,(lucide-icon 'x 15 (lambda () (zune-color dark-sig 'muted)))))))
                         (text (font-size 12.0 wrap none color ,ZUNE-ORANGE)
                               ,(if tr (string-append (ncm-track-title tr) " — " (ncm-track-artist tr)) ""))
                         ,(ui-show (make-computed (lambda () (null? (signal-get pls-sig))))
                            (lambda ()
                              `(text (font-size 12.0 color ,(lambda () (zune-color dark-sig 'muted)))
                                     "请先登录网易云账号以同步你的个人歌单")))
                         ,(zune-scroll-box dark-sig (lambda () 240.0) 4
                            (ui-for pls-sig
                              (lambda (pl) (car pl))
                              (lambda (pl-sig)
                                (let ((pl (untrack (lambda () (signal-get pl-sig)))))
                                  (pressable
                                    (lambda (_)
                                      (if tr (nune-add-track-to-playlist! app (list-ref pl 0) (list-ref pl 1) tr))
                                      (signal-set! target-sig #f))
                                    (lambda (h _a _f)
                                      `(box (height 38 flex-shrink 0 direction row align center justify space-between
                                             padding (0 12)
                                             bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) (zune-color dark-sig 'bg))))
                                         (text (font-size 13.0 weight 600 wrap none
                                                color ,(lambda () (zune-color dark-sig 'text)))
                                               ,(list-ref pl 1))
                                         (text (font-size 11.0 wrap none
                                                color ,(lambda () (zune-color dark-sig 'muted)))
                                               ,(string-append (number->string (list-ref pl 3)) " 首"))))))))))))))))))
))
