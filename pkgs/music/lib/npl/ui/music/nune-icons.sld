; (npl ui music nune-icons) — Crisp Lucide-Style Vector Icons on 24x24 Grid.
(define-library (npl ui music nune-icons)
  (export lucide-icon)
  (import (scheme base)
          (scheme inexact)
          (npl ui signal)
          (npl ui canvas)
          (npl ui path))
  (begin
    ;; Draw a Lucide-style vector icon scaled from 24x24 viewBox to (size x size).
    ;; color-or-fn: RGBA u32 or 0-arg reactive thunk returning RGBA u32.
    (define (lucide-icon name size color-or-fn)
      (let ((sz (inexact size)))
        (canvas sz sz
          (lambda (p w h)
            (let* ((col (if (procedure? color-or-fn) (color-or-fn) color-or-fn))
                   (s (/ w 24.0))
                   (sw (max 1.35 (* 1.9 s)))
                   (pt (lambda (v) (* v s)))
                   (ln (lambda (x1 y1 x2 y2)
                         (painter-line! p (pt x1) (pt y1) (pt x2) (pt y2) sw col)))
                   (stroke-path
                     (lambda (fn)
                       (let ((pb (make-path)))
                         (fn pb pt)
                         (painter-path! p pb col sw #f))))
                   (fill-path
                     (lambda (fn)
                       (let ((pb (make-path)))
                         (fn pb pt)
                         (painter-path! p pb col 0.0 #t)))))
              (cond
                ;; Lucide: play (filled triangle)
                ((eq? name 'play)
                 (fill-path
                   (lambda (pb pt)
                     (path-move-to! pb (pt 6.5) (pt 4.5))
                     (path-line-to! pb (pt 19.5) (pt 12.0))
                     (path-line-to! pb (pt 6.5) (pt 19.5))
                     (path-close! pb))))

                ;; Lucide: pause (two vertical bars)
                ((eq? name 'pause)
                 (painter-quad! p (pt 6.0) (pt 4.5) (pt 4.0) (pt 15.0) col (pt 1.0))
                 (painter-quad! p (pt 14.0) (pt 4.5) (pt 4.0) (pt 15.0) col (pt 1.0)))

                ;; Lucide: skip-back
                ((eq? name 'skip-back)
                 (ln 5.0 5.0 5.0 19.0)
                 (fill-path
                   (lambda (pb pt)
                     (path-move-to! pb (pt 19.0) (pt 5.0))
                     (path-line-to! pb (pt 9.0) (pt 12.0))
                     (path-line-to! pb (pt 19.0) (pt 19.0))
                     (path-close! pb))))

                ;; Lucide: skip-forward
                ((eq? name 'skip-forward)
                 (ln 19.0 5.0 19.0 19.0)
                 (fill-path
                   (lambda (pb pt)
                     (path-move-to! pb (pt 5.0) (pt 5.0))
                     (path-line-to! pb (pt 15.0) (pt 12.0))
                     (path-line-to! pb (pt 5.0) (pt 19.0))
                     (path-close! pb))))

                ;; Lucide: shuffle
                ((eq? name 'shuffle)
                 (ln 2.0 18.0 7.0 18.0)
                 (ln 7.0 18.0 15.0 6.0)
                 (ln 15.0 6.0 21.0 6.0)
                 (ln 18.0 3.0 21.0 6.0)
                 (ln 18.0 9.0 21.0 6.0)
                 (ln 2.0 6.0 7.0 6.0)
                 (ln 7.0 6.0 9.5 9.8)
                 (ln 12.5 14.2 15.0 18.0)
                 (ln 15.0 18.0 21.0 18.0)
                 (ln 18.0 15.0 21.0 18.0)
                 (ln 18.0 21.0 21.0 18.0))

                ;; Lucide: repeat / repeat-1
                ((or (eq? name 'repeat) (eq? name 'repeat-1))
                 (ln 17.0 2.5 21.0 6.0)
                 (ln 17.0 9.5 21.0 6.0)
                 (ln 3.0 11.0 3.0 7.5)
                 (ln 3.0 7.5 4.5 6.0)
                 (ln 4.5 6.0 21.0 6.0)
                 (ln 7.0 21.5 3.0 18.0)
                 (ln 7.0 14.5 3.0 18.0)
                 (ln 21.0 13.0 21.0 16.5)
                 (ln 21.0 16.5 19.5 18.0)
                 (ln 19.5 18.0 3.0 18.0)
                 (if (eq? name 'repeat-1)
                     (begin
                       (ln 11.5 10.0 12.5 9.0)
                       (ln 12.5 9.0 12.5 15.0))))

                ;; Lucide: heart (outline or filled)
                ((or (eq? name 'heart) (eq? name 'heart-filled))
                 (let ((draw-fn (if (eq? name 'heart-filled) fill-path stroke-path)))
                   (draw-fn
                     (lambda (pb pt)
                       (path-move-to! pb (pt 12.0) (pt 20.5))
                       (path-cubic-to! pb (pt 12.0) (pt 20.5) (pt 3.0) (pt 14.2) (pt 3.0) (pt 8.5))
                       (path-cubic-to! pb (pt 3.0) (pt 5.4) (pt 5.4) (pt 3.5) (pt 8.0) (pt 3.5))
                       (path-cubic-to! pb (pt 9.9) (pt 3.5) (pt 11.3) (pt 4.6) (pt 12.0) (pt 6.0))
                       (path-cubic-to! pb (pt 12.7) (pt 4.6) (pt 14.1) (pt 3.5) (pt 16.0) (pt 3.5))
                       (path-cubic-to! pb (pt 18.6) (pt 3.5) (pt 21.0) (pt 5.4) (pt 21.0) (pt 8.5))
                       (path-cubic-to! pb (pt 21.0) (pt 14.2) (pt 12.0) (pt 20.5) (pt 12.0) (pt 20.5))
                       (path-close! pb)))))

                ;; Lucide: list-music (Play Queue)
                ((eq? name 'list-music)
                 (ln 3.0 6.0 14.0 6.0)
                 (ln 3.0 11.5 12.0 11.5)
                 (ln 3.0 17.0 9.5 17.0)
                 (ln 17.0 16.5 17.0 6.0)
                 (ln 17.0 6.0 21.0 7.5)
                 (painter-circle! p (pt 15.0) (pt 17.0) (pt 2.3) col))

                ;; Lucide: sliders-horizontal (Equalizer)
                ((eq? name 'sliders)
                 (ln 4.0 6.0 9.0 6.0)
                 (ln 13.0 6.0 20.0 6.0)
                 (painter-circle! p (pt 11.0) (pt 6.0) (pt 2.0) col)
                 (ln 4.0 12.0 14.0 12.0)
                 (ln 18.0 12.0 20.0 12.0)
                 (painter-circle! p (pt 16.0) (pt 12.0) (pt 2.0) col)
                 (ln 4.0 18.0 7.0 18.0)
                 (ln 11.0 18.0 20.0 18.0)
                 (painter-circle! p (pt 9.0) (pt 18.0) (pt 2.0) col))

                ;; Lucide: plus (Add to Playlist)
                ((eq? name 'plus)
                 (ln 12.0 5.0 12.0 19.0)
                 (ln 5.0 12.0 19.0 12.0))

                ;; Lucide: search
                ((eq? name 'search)
                 (stroke-path
                   (lambda (pb pt)
                     (path-arc! pb (pt 10.5) (pt 10.5) (pt 6.5) 0.0 6.28318)))
                 (ln 15.5 15.5 20.5 20.5))

                ;; Lucide: radio (Personal FM / Radar)
                ((eq? name 'radio)
                 (painter-circle! p (pt 12.0) (pt 12.0) (pt 2.2) col)
                 (stroke-path
                   (lambda (pb pt)
                     (path-arc! pb (pt 12.0) (pt 12.0) (pt 5.8) -0.9 0.9)))
                 (stroke-path
                   (lambda (pb pt)
                     (path-arc! pb (pt 12.0) (pt 12.0) (pt 5.8) 2.24 4.04)))
                 (stroke-path
                   (lambda (pb pt)
                     (path-arc! pb (pt 12.0) (pt 12.0) (pt 9.4) -0.8 0.8)))
                 (stroke-path
                   (lambda (pb pt)
                     (path-arc! pb (pt 12.0) (pt 12.0) (pt 9.4) 2.34 3.94))))

                ;; Lucide: sparkles (Daily Recommend)
                ((eq? name 'sparkles)
                 (fill-path
                   (lambda (pb pt)
                     (path-move-to! pb (pt 12.0) (pt 2.5))
                     (path-line-to! pb (pt 14.3) (pt 9.7))
                     (path-line-to! pb (pt 21.5) (pt 12.0))
                     (path-line-to! pb (pt 14.3) (pt 14.3))
                     (path-line-to! pb (pt 12.0) (pt 21.5))
                     (path-line-to! pb (pt 9.7) (pt 14.3))
                     (path-line-to! pb (pt 2.5) (pt 12.0))
                     (path-line-to! pb (pt 9.7) (pt 9.7))
                     (path-close! pb))))

                ;; Lucide: volume-2 / volume-x
                ((or (eq? name 'volume) (eq? name 'volume-mute))
                 (fill-path
                   (lambda (pb pt)
                     (path-move-to! pb (pt 3.0) (pt 9.0))
                     (path-line-to! pb (pt 7.0) (pt 9.0))
                     (path-line-to! pb (pt 12.0) (pt 5.0))
                     (path-line-to! pb (pt 12.0) (pt 19.0))
                     (path-line-to! pb (pt 7.0) (pt 15.0))
                     (path-line-to! pb (pt 3.0) (pt 15.0))
                     (path-close! pb)))
                 (if (eq? name 'volume-mute)
                     (begin (ln 16.0 9.0 21.0 15.0) (ln 21.0 9.0 16.0 15.0))
                     (begin
                       (stroke-path (lambda (pb pt) (path-arc! pb (pt 12.0) (pt 12.0) (pt 4.5) -0.8 0.8)))
                       (stroke-path (lambda (pb pt) (path-arc! pb (pt 12.0) (pt 12.0) (pt 8.0) -0.8 0.8))))))

                ;; Lucide: x (close)
                ((eq? name 'x)
                 (ln 6.0 6.0 18.0 18.0)
                 (ln 18.0 6.0 6.0 18.0))

                (else
                 (painter-circle! p (pt 12.0) (pt 12.0) (pt 5.0) col))))))))
))
