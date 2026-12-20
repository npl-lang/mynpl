(import (scheme base) (scheme cxr) (scheme file) (scheme process-context)
        (npl ui) (fieldbook theme) (fieldbook reader))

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

(let ((w 1112) (h 818) (args (cdr (command-line))))
  ;; The native headless one-frame API does not publish resize events.
  (signal-set! window-size-signal (vector w h))
  (let ((book (load-fieldbook (fieldbook-default-fixtures))))
    (cond
      ((null? args)
       (set-theme! fieldbook-light)
       (ui-run "Fieldbook | Markdown reader" w h (fieldbook-view book #f)))
      ((and (= (length args) 3) (string=? (car args) "--headless")
            (member (cadr args) '("light" "dark")))
       (let ((dark? (string=? (cadr args) "dark")))
         (set-theme! (if dark? fieldbook-dark fieldbook-light))
         (write-ppm (caddr args) w h (ui-run-headless-frame w h (fieldbook-view book dark?)))))
      (else (error "usage: fieldbook [--headless light|dark PATH]")))))
