(import (scheme base) (scheme cxr) (scheme file) (scheme process-context)
        (npl ui) (fieldbook showcase))

(define (write-ppm path w h rgba)
  (unless (= (bytevector-length rgba) (* w h 4))
    (error "unexpected headless frame size"))
  (call-with-port (open-binary-output-file path)
    (lambda (port)
      (write-bytevector
        (string->utf8 (string-append "P6\n" (number->string w) " "
                                     (number->string h) "\n255\n"))
        port)
      (let ((row (make-bytevector (* w 3))))
        (do ((y 0 (+ y 1))) ((= y h))
          (do ((x 0 (+ x 1))) ((= x w))
            (let ((a (* 4 (+ x (* w y)))) (b (* 3 x)))
              (bytevector-copy! row b rgba a (+ a 3))))
          (write-bytevector row port))))))

(let ((args (cdr (command-line))))
  (cond
      ((null? args)
       (set-theme! (studio-palette "Graphite" #f))
       (ui-run "Fieldbook | Knowledge workspace" 1440 880 (studio-view "workspace" "Graphite" #f)))
      ((and (memv (length args) '(4 5 7)) (string=? (car args) "--headless")
            (member (cadr args) '("light" "dark")) (assoc (caddr args) studio-tabs))
       (let ((dark? (string=? (cadr args) "dark"))
             (theme (if (>= (length args) 5) (list-ref args 4) "Graphite"))
             (w (if (= (length args) 7) (string->number (list-ref args 5)) 1440))
             (h (if (= (length args) 7) (string->number (list-ref args 6)) 880)))
         (unless (member theme studio-themes) (error "unknown Fieldbook theme" theme))
         (unless (and (exact-integer? w) (> w 0) (exact-integer? h) (> h 0))
           (error "expected positive integer frame dimensions"))
         ;; A headless frame does not publish resize events.
         (signal-set! window-size-signal (vector w h))
         (set-theme! (studio-palette theme dark?))
         (write-ppm (cadddr args) w h
           (ui-run-headless-frame w h (studio-view (caddr args) theme dark?)))))
      (else (error "usage: fieldbook [--headless light|dark workspace|components|themes PATH [PRESET [W H]]]"))))
