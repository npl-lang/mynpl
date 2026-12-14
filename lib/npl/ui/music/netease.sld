; (npl ui music netease) — NetEase Cloud Music (https://music.163.com/) Client.
;
; References open-source GitHub client endpoints (NeteaseCloudMusicApi / musicbox):
;   - Search:    https://music.163.com/api/cloudsearch/pc (fallback: /api/search/get/web)
;   - Playlist:  https://music.163.com/api/v6/playlist/detail?id=<id>&n=50
;   - Song URL:  https://music.163.com/api/song/enhance/player/url/v1?ids=[<id>]&level=standard&encodeType=mp3
;                (fallback: https://music.163.com/song/media/outer/url?id=<id>.mp3)
;   - Lyrics:    https://music.163.com/api/song/lyric?lv=-1&tv=-1&id=<id>
;   - Cover Art: picUrl?param=300y300 decoded via libavformat/libavcodec
(define-library (npl ui music netease)
  (export make-ncm-track ncm-track?
          ncm-track-id ncm-track-title ncm-track-artist
          ncm-track-album ncm-track-duration-ms ncm-track-cover-url
          ncm-track-artist-id ncm-track-album-id
          ncm-chart-hot ncm-chart-new ncm-chart-soaring ncm-chart-original
          ncm-search ncm-playlist ncm-artist-tracks ncm-album-tracks
          ncm-song-url ncm-lyrics
          ncm-parse-lrc ncm-lyric-at-time
          ncm-fetch-cover-image
          ncm-demo-tracks
          ncm-format-ms)
  (import (scheme base)
          (scheme char)
          (scheme inexact)
          (npl http)
          (npl json)
          (npl uri)
          (npl ui native))
  (begin
    (define ncm-chart-hot 3778678)       ; 网易云热歌榜
    (define ncm-chart-new 3779629)       ; 网易云新歌榜
    (define ncm-chart-soaring 19723756)  ; 网易云飙升榜
    (define ncm-chart-original 2884035)  ; 网易云原创榜

    (define-record-type <ncm-track>
      (%make-ncm-track id title artist album duration-ms cover-url artist-id album-id)
      ncm-track?
      (id ncm-track-id)
      (title ncm-track-title)
      (artist ncm-track-artist)
      (album ncm-track-album)
      (duration-ms ncm-track-duration-ms)
      (cover-url ncm-track-cover-url)
      (artist-id ncm-track-artist-id)
      (album-id ncm-track-album-id))

    (define (make-ncm-track id title artist album duration-ms cover-url . opt)
      (let ((aid (if (and (pair? opt) (number? (car opt))) (car opt) 0))
            (alid (if (and (pair? opt) (pair? (cdr opt)) (number? (cadr opt))) (cadr opt) 0)))
        (%make-ncm-track id title artist album duration-ms cover-url aid alid)))

    (define ncm-headers
      '(("User-Agent" . "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36")
        ("Referer" . "https://music.163.com/")
        ("Origin" . "https://music.163.com")
        ("Accept" . "application/json, text/plain, */*")
        ("X-Real-IP" . "118.88.80.80")
        ("Cookie" . "os=pc; appver=2.9.7; NMTID=00O_npl_nune_player")))

    (define (jref obj key default)
      (if (list? obj)
          (let ((p (assq key obj)))
            (if (and p (not (eq? (cdr p) 'null)))
                (cdr p)
                default))
          default))

    (define (vec->list-safe v)
      (cond
        ((vector? v) (vector->list v))
        ((list? v) v)
        (else '())))

    (define (join-strings sep lst)
      (if (null? lst)
          ""
          (let loop ((rest (cdr lst)) (acc (car lst)))
            (if (null? rest)
                acc
                (loop (cdr rest) (string-append acc sep (car rest)))))))

    (define (http-get-json url)
      (guard (exn (else #f))
        (let ((resp (http-get url ncm-headers)))
          (if (and resp (= (http-response-status resp) 200))
              (let ((body (http-response-body resp)))
                (string->json
                  (if (bytevector? body) (utf8->string body) body)))
              #f))))

    (define (parse-song-obj s)
      (let* ((id (jref s 'id 0))
             (title (let ((n (jref s 'name "Untitled")))
                      (if (string? n) n "Untitled")))
             (ar-list (let ((a1 (jref s 'ar #f)))
                        (vec->list-safe (if a1 a1 (jref s 'artists #())))))
             (artist-names
               (let loop ((xs ar-list) (acc '()))
                 (if (null? xs)
                     (reverse acc)
                     (let ((nm (jref (car xs) 'name #f)))
                       (loop (cdr xs) (if (string? nm) (cons nm acc) acc))))))
             (artist (if (null? artist-names) "Unknown Artist"
                         (join-strings " / " artist-names)))
             (artist-id (if (pair? ar-list)
                            (let ((aid (jref (car ar-list) 'id 0)))
                              (if (number? aid) aid 0))
                            0))
             (al (let ((a1 (jref s 'al #f)))
                   (if a1 a1 (jref s 'album '()))))
             (album-id (let ((alid (jref al 'id 0)))
                         (if (number? alid) alid 0)))
             (album (let ((an (jref al 'name "Single")))
                      (if (string? an) an "Single")))
             (cover (let ((u (jref al 'picUrl "")))
                      (if (string? u) u "")))
             (dur (let ((d1 (jref s 'dt #f)))
                    (if (number? d1) d1
                        (let ((d2 (jref s 'duration 0)))
                          (if (number? d2) d2 0))))))
        (make-ncm-track id title artist album dur cover artist-id album-id)))

    (define (take-n lst n)
      (let loop ((xs lst) (k n) (acc '()))
        (if (or (null? xs) (<= k 0))
            (reverse acc)
            (loop (cdr xs) (- k 1) (cons (car xs) acc)))))

    ;; Search songs on https://music.163.com/
    (define (ncm-search query . opt-limit)
      (let* ((limit (if (pair? opt-limit) (car opt-limit) 20))
             (q (uri-encode query))
             (url1 (string-append "https://music.163.com/api/cloudsearch/pc?s="
                                  q "&type=1&offset=0&limit=" (number->string limit)))
             (url2 (string-append "https://music.163.com/api/search/get/web?s="
                                  q "&type=1&offset=0&limit=" (number->string limit)))
             (json (let ((j1 (http-get-json url1)))
                     (if (and j1 (jref (jref j1 'result '()) 'songs #f))
                         j1
                         (http-get-json url2)))))
        (if (not json)
            '()
            (let* ((res (jref json 'result '()))
                   (songs (vec->list-safe (jref res 'songs #()))))
              (map parse-song-obj (take-n songs limit))))))

    ;; Fetch a NetEase Cloud Music playlist / chart by ID
    (define (ncm-playlist playlist-id . opt-limit)
      (let* ((limit (if (pair? opt-limit) (car opt-limit) 30))
             (url (string-append "https://music.163.com/api/v6/playlist/detail?id="
                                 (number->string playlist-id)
                                 "&n=" (number->string limit)))
             (json (http-get-json url)))
        (if (not json)
            '()
            (let* ((pl (jref json 'playlist '()))
                   (tracks (vec->list-safe (jref pl 'tracks #()))))
              (map parse-song-obj (take-n tracks limit))))))

    ;; Fetch top songs for an artist by artist-id (falling back to search by name)
    (define (ncm-artist-tracks artist-id artist-name . opt-limit)
      (let* ((limit (if (pair? opt-limit) (car opt-limit) 30))
             (from-id
               (if (and (number? artist-id) (> artist-id 0))
                   (let* ((url (string-append "https://music.163.com/api/v1/artist/"
                                              (number->string artist-id)))
                          (json (http-get-json url)))
                     (if json
                         (let ((songs (vec->list-safe (jref json 'hotSongs #()))))
                           (map parse-song-obj (take-n songs limit)))
                         '()))
                   '())))
        (if (pair? from-id)
            from-id
            (if (and (string? artist-name) (> (string-length artist-name) 0))
                (ncm-search artist-name limit)
                '()))))

    ;; Fetch full tracklist for an album by album-id (falling back to search)
    (define (ncm-album-tracks album-id album-name artist-name)
      (let ((from-id
              (if (and (number? album-id) (> album-id 0))
                  (let* ((url (string-append "https://music.163.com/api/v1/album/"
                                             (number->string album-id)))
                         (json (http-get-json url)))
                    (if json
                        (let ((songs (vec->list-safe (jref json 'songs #()))))
                          (map parse-song-obj songs))
                        '()))
                  '())))
        (if (pair? from-id)
            from-id
            (if (and (string? album-name) (> (string-length album-name) 0))
                (ncm-search (string-append album-name " " (if (string? artist-name) artist-name "")) 20)
                '()))))

    (define (extract-url-from-json json)
      (if (not json)
          #f
          (let ((data (vec->list-safe (jref json 'data #()))))
            (if (pair? data)
                (let ((u (jref (car data) 'url #f)))
                  (if (and (string? u) (> (string-length u) 8)) u #f))
                #f))))

    ;; Resolve direct MP3/stream URL for a track ID.
    ;; Tries v1 standard endpoint, then legacy br=128000 endpoint (which often
    ;; returns free/30s trial streams). Returns #f when VIP/copyright restricted
    ;; instead of falling back to /song/media/outer/url (which redirects to 404 HTML).
    (define (ncm-song-url track-id)
      (let* ((id-str (number->string track-id))
             (url-v1 (string-append
                       "https://music.163.com/api/song/enhance/player/url/v1?ids=["
                       id-str "]&level=standard&encodeType=mp3"))
             (url-legacy (string-append
                           "https://music.163.com/api/song/enhance/player/url?ids=["
                           id-str "]&br=128000"))
             (u1 (extract-url-from-json (http-get-json url-v1))))
        (if u1
            u1
            (extract-url-from-json (http-get-json url-legacy)))))

    ;; Parse LRC formatted lyrics ("[mm:ss.xx]text") into sorted list of (seconds . text)
    (define (parse-digits s start end)
      (let loop ((i start) (acc 0))
        (if (>= i end)
            acc
            (let ((c (string-ref s i)))
              (if (and (char>=? c #\0) (char<=? c #\9))
                  (loop (+ i 1) (+ (* acc 10) (- (char->integer c) 48)))
                  #f)))))

    (define (split-lines str)
      (let ((n (string-length str)))
        (let loop ((i 0) (start 0) (acc '()))
          (cond
            ((>= i n)
             (reverse (cons (substring str start n) acc)))
            ((char=? (string-ref str i) #\newline)
             (let ((end (if (and (> i start) (char=? (string-ref str (- i 1)) #\return))
                            (- i 1) i)))
               (loop (+ i 1) (+ i 1) (cons (substring str start end) acc))))
            (else (loop (+ i 1) start acc))))))

    (define (find-char s ch start)
      (let ((n (string-length s)))
        (let loop ((i start))
          (cond ((>= i n) #f)
                ((char=? (string-ref s i) ch) i)
                (else (loop (+ i 1)))))))

    (define (trim-spaces s)
      (let* ((n (string-length s))
             (lo (let loop ((i 0))
                   (if (and (< i n) (char-whitespace? (string-ref s i)))
                       (loop (+ i 1)) i)))
             (hi (let loop ((j n))
                   (if (and (> j lo) (char-whitespace? (string-ref s (- j 1))))
                       (loop (- j 1)) j))))
        (substring s lo hi)))

    (define (ncm-parse-lrc lrc-str)
      (if (not (string? lrc-str))
          '()
          (let loop ((lines (split-lines lrc-str)) (acc '()))
            (if (null? lines)
                (reverse acc)
                (let* ((ln (car lines))
                       (n (string-length ln)))
                  (if (and (>= n 8) (char=? (string-ref ln 0) #\[))
                      (let ((close (find-char ln #\] 1))
                            (colon (find-char ln #\: 1)))
                        (if (and close colon (< colon close))
                            (let* ((min-v (parse-digits ln 1 colon))
                                   (dot (find-char ln #\. (+ colon 1)))
                                   (sec-end (if (and dot (< dot close)) dot close))
                                   (sec-v (parse-digits ln (+ colon 1) sec-end))
                                   (frac-v (if (and dot (< (+ dot 1) close))
                                               (let ((fv (parse-digits ln (+ dot 1) close))
                                                     (flen (- close (+ dot 1))))
                                                 (if fv (/ (inexact fv) (expt 10.0 flen)) 0.0))
                                               0.0))
                                   (txt (trim-spaces (substring ln (+ close 1) n))))
                              (if (and min-v sec-v (> (string-length txt) 0))
                                  (loop (cdr lines)
                                        (cons (cons (+ (* min-v 60.0) sec-v frac-v) txt) acc))
                                  (loop (cdr lines) acc)))
                            (loop (cdr lines) acc)))
                      (loop (cdr lines) acc)))))))

    (define (ncm-lyrics track-id)
      (let* ((url (string-append "https://music.163.com/api/song/lyric?lv=-1&tv=-1&id="
                                 (number->string track-id)))
             (json (http-get-json url)))
        (if (not json)
            '()
            (let* ((lrc-obj (jref json 'lrc '()))
                   (raw (jref lrc-obj 'lyric "")))
              (ncm-parse-lrc raw)))))

    ;; Return index of active lyric line for current playback time
    (define (ncm-lyric-at-time lyrics pos-sec)
      (let loop ((xs lyrics) (i 0) (best 0))
        (if (null? xs)
            best
            (if (<= (caar xs) (+ pos-sec 0.15))
                (loop (cdr xs) (+ i 1) i)
                best))))

    ;; Fetch album cover image and decode into a GPU image ID via libavcodec
    (define (ncm-fetch-cover-image cover-url . opt-size)
      (if (or (not (string? cover-url)) (= (string-length cover-url) 0)
              (not (ui-media-available?)))
          -1
          (guard (exn (else -1))
            (let* ((sz (if (pair? opt-size) (car opt-size) 240))
                   (sized-url (string-append cover-url "?param="
                                             (number->string sz) "y"
                                             (number->string sz)))
                   (resp (http-get sized-url ncm-headers)))
              (if (and resp (= (http-response-status resp) 200))
                  (let ((body (http-response-body resp)))
                    (if (bytevector? body)
                        (ui-media-decode-image body sz sz)
                        -1))
                  -1)))))

    (define (pad2 n)
      (if (< n 10)
          (string-append "0" (number->string n))
          (number->string n)))

    (define (ncm-format-ms ms)
      (let* ((total-sec (max 0 (exact (floor (/ ms 1000.0)))))
             (m (quotient total-sec 60))
             (s (modulo total-sec 60)))
        (string-append (number->string m) ":" (pad2 s))))

    ;; Curated NetEase Cloud Music catalog used immediately before network sync
    ;; or in offline/headless CI environments.
    (define (ncm-demo-tracks)
      (list
        (make-ncm-track 186016 "晴天" "周杰伦" "叶惠美" 269000 "")
        (make-ncm-track 185809 "夜曲" "周杰伦" "十一月的萧邦" 226000 "")
        (make-ncm-track 65766  "富士山下" "陈奕迅" "What's Going On...?" 259000 "")
        (make-ncm-track 2116   "红豆" "王菲" "唱游" 255000 "")
        (make-ncm-track 281951 "海阔天空" "Beyond" "乐与怒" 326000 "")
        (make-ncm-track 1407551413 "Mojito" "周杰伦" "Mojito" 185000 "")
        (make-ncm-track 27808044 "平凡之路" "朴树" "猎户星座" 302000 "")
        (make-ncm-track 1824020873 "孤勇者" "陈奕迅" "孤勇者" 256000 "")
        (make-ncm-track 1901371647 "起风了" "买辣椒也用券" "起风了" 325000 "")
        (make-ncm-track 418603077 "成都" "赵雷" "无法长大" 328000 "")))
))
