; (npl ui music nune-persist) — Playback State & Queue Persistence (~/.npl/nune-playback.meta).
(define-library (npl ui music nune-persist)
  (export nune-save-playback! nune-load-playback)
  (import (scheme base)
          (scheme file)
          (scheme read)
          (scheme write)
          (scheme process-context)
          (npl ui music netease))
  (begin
    (define (playback-file-path)
      (let ((npl-home (get-environment-variable "NPL_HOME"))
            (home (get-environment-variable "HOME"))
            (win-home (get-environment-variable "USERPROFILE")))
        (cond
          ((and npl-home (> (string-length npl-home) 0))
           (string-append npl-home "/nune-playback.meta"))
          ((and home (> (string-length home) 0))
           (string-append home "/.npl/nune-playback.meta"))
          ((and win-home (> (string-length win-home) 0))
           (string-append win-home "/.npl/nune-playback.meta"))
          (else "nune-playback.meta"))))

    (define (track->datum tr)
      (list (ncm-track-id tr)
            (ncm-track-title tr)
            (ncm-track-artist tr)
            (ncm-track-album tr)
            (ncm-track-duration-ms tr)
            (ncm-track-cover-url tr)
            (ncm-track-artist-id tr)
            (ncm-track-album-id tr)
            (ncm-track-fee tr)))

    (define (datum->track d)
      (if (and (list? d) (>= (length d) 6))
          (make-ncm-track
            (list-ref d 0)
            (list-ref d 1)
            (list-ref d 2)
            (list-ref d 3)
            (list-ref d 4)
            (list-ref d 5)
            (if (> (length d) 6) (list-ref d 6) 0)
            (if (> (length d) 7) (list-ref d 7) 0)
            (if (> (length d) 8) (list-ref d 8) 0))
          #f))

    (define (take-at-most xs n)
      (let loop ((ys xs) (k n) (acc '()))
        (if (or (null? ys) (<= k 0))
            (reverse acc)
            (loop (cdr ys) (- k 1) (cons (car ys) acc)))))

    (define (slice-window xs start count)
      (let drop ((ys xs) (k start))
        (if (or (null? ys) (<= k 0))
            (take-at-most ys count)
            (drop (cdr ys) (- k 1)))))

    ;; Save playback snapshot: keeps a 100-track window guaranteed to include
    ;; the active track, with idx stored relative to that window.
    (define (nune-save-playback! queue queue-name idx pos-sec vol shuffle? repeat eq-vec viz-mode dark?)
      (guard (exn (else #f))
        (let* ((path (playback-file-path))
               (n (length queue))
               (safe-idx (if (> n 0) (max 0 (min (- n 1) idx)) 0))
               (win-size 100)
               (start (if (<= n win-size)
                          0
                          (max 0 (min (- n win-size) (- safe-idx 25)))))
               (rel-idx (- safe-idx start))
               (q-data (map track->datum (slice-window queue start win-size))))
          (call-with-output-file path
            (lambda (port)
              (write (list 'nune-playback-v1
                           queue-name
                           rel-idx
                           pos-sec
                           vol
                           shuffle?
                           repeat
                           (vector->list eq-vec)
                           viz-mode
                           dark?
                           q-data)
                     port)
              (newline port))))))

    ;; Load saved playback snapshot -> alist or #f
    (define (nune-load-playback)
      (guard (exn (else #f))
        (let ((path (playback-file-path)))
          (if (not (file-exists? path))
              #f
              (let ((d (call-with-input-file path read)))
                (if (and (list? d) (eq? (car d) 'nune-playback-v1) (>= (length d) 11))
                    (let* ((raw-q (list-ref d 10))
                           (tracks (let loop ((xs raw-q) (acc '()))
                                     (if (null? xs)
                                         (reverse acc)
                                         (let ((tr (datum->track (car xs))))
                                           (loop (cdr xs) (if tr (cons tr acc) acc)))))))
                      (if (pair? tracks)
                          (list (cons 'queue-name (list-ref d 1))
                                (cons 'idx        (list-ref d 2))
                                (cons 'pos-sec    (list-ref d 3))
                                (cons 'vol        (list-ref d 4))
                                (cons 'shuffle    (list-ref d 5))
                                (cons 'repeat     (list-ref d 6))
                                (cons 'eq         (list->vector (list-ref d 7)))
                                (cons 'viz        (list-ref d 8))
                                (cons 'dark       (list-ref d 9))
                                (cons 'queue      tracks))
                          #f))
                    #f))))))
))
