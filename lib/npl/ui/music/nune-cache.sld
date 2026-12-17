; (npl ui music nune-cache) — Local Disk Cache for Cover Art & Audio Streams.
;
; Stores compressed cover thumbnails (~10 KB) and audio tracks (~3-5 MB) under
; ~/.npl/cache/nune/{covers,audio} so:
;   1. In-memory GPU/RGBA cover cache stays tiny (24 slots x 160px ~= 2.4 MB)
;      while evicted covers reload from SSD in <2ms with zero network traffic.
;   2. Replayed / seeked tracks open directly from local disk in FFmpeg with
;      tiny 32 KB file buffers instead of TLS/HTTP sockets, eliminating network
;      stalls and cutting RAM footprint.
(define-library (npl ui music nune-cache)
  (export nune-cache-cover-bytes
          nune-cache-audio-path
          nune-cache-audio-async!)
  (import (scheme base)
          (scheme file)
          (scheme process-context)
          (npl fs)
          (npl http)
          (npl ui async)
          (npl ui music qrcode)
          (npl thread virtual))
  (begin
    (define cache-dirs-ready? #f)
    (define cache-root-cached #f)

    (define (cache-root-dir)
      (if cache-root-cached
          cache-root-cached
          (let ((npl-home (get-environment-variable "NPL_HOME"))
                (home (get-environment-variable "HOME"))
                (win-home (get-environment-variable "USERPROFILE")))
            (let ((root
                    (cond
                      ((and npl-home (> (string-length npl-home) 0))
                       (string-append npl-home "/cache/nune"))
                      ((and home (> (string-length home) 0))
                       (string-append home "/.npl/cache/nune"))
                      ((and win-home (> (string-length win-home) 0))
                       (string-append win-home "/.npl/cache/nune"))
                      (else ".nune-cache"))))
              (set! cache-root-cached root)
              root))))

    (define (ensure-cache-dirs!)
      (if (not cache-dirs-ready?)
          (guard (exn (else #f))
            (let ((root (cache-root-dir)))
              (make-directory* (string-append root "/covers"))
              (make-directory* (string-append root "/audio"))
              (set! cache-dirs-ready? #t)))))

    (define (read-file-bytes path)
      (guard (exn (else #f))
        (if (not (file-exists? path))
            #f
            (let ((port (open-binary-input-file path)))
              (let loop ((chunks '()) (total 0))
                (let ((buf (read-bytevector 32768 port)))
                  (if (or (eof-object? buf) (= (bytevector-length buf) 0))
                      (begin
                        (close-port port)
                        (if (= total 0)
                            #f
                            (let ((out (make-bytevector total 0)))
                              (let copy ((cs (reverse chunks)) (off 0))
                                (if (null? cs)
                                    out
                                    (let* ((c (car cs)) (n (bytevector-length c)))
                                      (bytevector-copy! out off c 0 n)
                                      (copy (cdr cs) (+ off n))))))))
                      (loop (cons buf chunks) (+ total (bytevector-length buf))))))))))

    (define (write-file-bytes-atomic! path bv)
      (guard (exn (else #f))
        (let ((tmp (string-append path ".tmp")))
          (let ((port (open-binary-output-file tmp)))
            (write-bytevector bv port)
            (close-port port))
          (if (file-exists? path) (delete-file path))
          (fs-rename tmp path)
          #t)))

    ;; Cover disk cache: returns raw compressed JPEG/PNG bytevector or #f
    (define (nune-cache-cover-bytes url sz fetch-bytes-fn)
      (ensure-cache-dirs!)
      (let* ((key (md5-hex (string-append url "#" (number->string sz))))
             (path (string-append (cache-root-dir) "/covers/" key ".img"))
             (cached (read-file-bytes path)))
        (if (and (bytevector? cached) (> (bytevector-length cached) 64))
            cached
            (let ((fresh (fetch-bytes-fn url sz)))
              (if (and (bytevector? fresh) (> (bytevector-length fresh) 64))
                  (begin
                    (write-file-bytes-atomic! path fresh)
                    fresh)
                  #f)))))

    ;; Audio disk cache: returns local path string if cached on disk, else #f
    (define (audio-cache-file track-id)
      (string-append (cache-root-dir) "/audio/" (number->string track-id) ".audio"))

    (define (nune-cache-audio-path track-id)
      (ensure-cache-dirs!)
      (let ((path (audio-cache-file track-id)))
        (if (and (file-exists? path)
                 (guard (exn (else #f))
                   (let ((p (open-binary-input-file path)))
                     (let ((hdr (read-bytevector 4096 p)))
                       (close-port p)
                       (and (bytevector? hdr) (>= (bytevector-length hdr) 4096))))))
            path
            #f)))

    ;; Background download of an audio track into local disk cache (no Cookie header)
    (define (nune-cache-audio-async! track-id url)
      (ensure-cache-dirs!)
      (let ((path (audio-cache-file track-id)))
        (if (and (not (file-exists? path))
                 (string? url) (> (string-length url) 8))
            (ui-spawn-async
              (lambda ()
                (guard (exn (else #f))
                  ;; Defer 3s so caching never competes with initial stream startup
                  (virtual-thread-sleep! 3.0)
                  (if (not (file-exists? path))
                      (let* ((hdrs (list (cons "User-Agent"
                                               "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36")))
                             (resp (http-get url hdrs)))
                        (if (and resp (= (http-response-status resp) 200))
                            (let ((body (http-response-body resp)))
                              (if (and (bytevector? body)
                                       (>= (bytevector-length body) 16384)
                                       (<= (bytevector-length body) (* 16 1024 1024)))
                                  (write-file-bytes-atomic! path body))))))))
              #f))))
))
