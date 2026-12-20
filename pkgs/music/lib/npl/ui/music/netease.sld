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
          ncm-track-fee ncm-track-vip? ncm-track-paid? ncm-track-fee-label
          ncm-set-cookie! ncm-get-cookie ncm-clear-cookie!
          ncm-qr-unikey ncm-qr-url ncm-qr-check
          ncm-sms-send ncm-login-captcha ncm-login-password
          ncm-account-status
          ncm-chart-hot ncm-chart-new ncm-chart-soaring ncm-chart-original
          ncm-search ncm-playlist ncm-artist-tracks ncm-album-tracks
          ncm-user-likelist ncm-like-song ncm-user-playlists ncm-playlist-add-track
          ncm-sub-artists ncm-sub-albums
          ncm-daily-recommend ncm-personal-fm ncm-similar-songs
          ncm-song-url ncm-lyrics
          ncm-parse-lrc ncm-lyric-at-time
          ncm-fetch-cover-bytes ncm-fetch-cover-image
          ncm-demo-tracks
          ncm-format-ms)
  (import (scheme base)
          (scheme char)
          (scheme inexact)
          (npl http)
          (npl json)
          (npl uri)
          (npl ui native)
          (npl ui media)
          (npl ui music qrcode))
  (begin
    (define ncm-chart-hot 3778678)       ; 网易云热歌榜
    (define ncm-chart-new 3779629)       ; 网易云新歌榜
    (define ncm-chart-soaring 19723756)  ; 网易云飙升榜
    (define ncm-chart-original 2884035)  ; 网易云原创榜

    (define-record-type <ncm-track>
      (%make-ncm-track id title artist album duration-ms cover-url artist-id album-id fee)
      ncm-track?
      (id ncm-track-id)
      (title ncm-track-title)
      (artist ncm-track-artist)
      (album ncm-track-album)
      (duration-ms ncm-track-duration-ms)
      (cover-url ncm-track-cover-url)
      (artist-id ncm-track-artist-id)
      (album-id ncm-track-album-id)
      (fee ncm-track-fee))

    (define (make-ncm-track id title artist album duration-ms cover-url . opt)
      (let* ((aid (if (and (pair? opt) (number? (car opt))) (car opt) 0))
             (rest1 (if (pair? opt) (cdr opt) '()))
             (alid (if (and (pair? rest1) (number? (car rest1))) (car rest1) 0))
             (rest2 (if (pair? rest1) (cdr rest1) '()))
             (fee (if (and (pair? rest2) (number? (car rest2))) (car rest2) 0)))
        (%make-ncm-track id title artist album duration-ms cover-url aid alid fee)))

    ;; NetEase fee semantics:
    ;;   0 = free, 1 = VIP only, 4 = paid album/single, 8 = free low-br / VIP SQ
    (define (ncm-track-vip? tr) (= (ncm-track-fee tr) 1))
    (define (ncm-track-paid? tr) (= (ncm-track-fee tr) 4))
    (define (ncm-track-fee-label tr)
      (let ((f (ncm-track-fee tr)))
        (cond
          ((= f 1) "VIP")
          ((= f 4) "付费")
          ((= f 8) "SQ")
          (else #f))))

    (define *ncm-base-cookie* "os=pc; appver=2.9.7; NMTID=00O_npl_nune_player")
    (define *ncm-session-cookie* "")

    (define (ncm-set-cookie! cookie-str)
      (set! *ncm-session-cookie*
            (if (and (string? cookie-str) (> (string-length cookie-str) 0))
                cookie-str "")))

    (define (ncm-get-cookie) *ncm-session-cookie*)
    (define (ncm-clear-cookie!) (set! *ncm-session-cookie* ""))

    (define (ncm-headers)
      (let ((cookie (if (> (string-length *ncm-session-cookie*) 0)
                        (string-append *ncm-base-cookie* "; " *ncm-session-cookie*)
                        *ncm-base-cookie*)))
        (list
          '("User-Agent" . "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36")
          '("Referer" . "https://music.163.com/")
          '("Origin" . "https://music.163.com")
          '("Accept" . "application/json, text/plain, */*")
          '("X-Real-IP" . "118.88.80.80")
          (cons "Cookie" cookie))))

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

    (define (header-name-eq-ci? a b)
      (let ((na (string-length a)) (nb (string-length b)))
        (and (= na nb)
             (let loop ((i 0))
               (or (>= i na)
                   (and (char=? (char-downcase (string-ref a i))
                                (char-downcase (string-ref b i)))
                        (loop (+ i 1))))))))

    (define (cookie-pair-from-set-cookie val)
      (let ((n (string-length val)))
        (let loop ((i 0))
          (cond ((>= i n) val)
                ((char=? (string-ref val i) #\;) (substring val 0 i))
                (else (loop (+ i 1)))))))

    (define (extract-set-cookies headers)
      (let loop ((hs headers) (acc '()))
        (if (null? hs)
            (join-strings "; " (reverse acc))
            (let ((h (car hs)))
              (if (and (pair? h) (string? (car h)) (string? (cdr h))
                       (header-name-eq-ci? (car h) "set-cookie"))
                  (loop (cdr hs) (cons (cookie-pair-from-set-cookie (cdr h)) acc))
                  (loop (cdr hs) acc))))))

    (define (http-get-json-and-cookies url)
      (guard (exn (else (values #f "")))
        (let ((resp (http-get url (ncm-headers))))
          (if (and resp (= (http-response-status resp) 200))
              (let* ((body (http-response-body resp))
                     (json (string->json (if (bytevector? body) (utf8->string body) body)))
                     (cookies (extract-set-cookies (http-response-headers resp))))
                (values json cookies))
              (values #f "")))))

    (define (http-get-json url)
      (let-values (((json _cookies) (http-get-json-and-cookies url)))
        json))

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
                          (if (number? d2) d2 0)))))
             (fee (let ((f1 (jref s 'fee #f)))
                    (if (number? f1) f1
                        (let* ((priv (jref s 'privilege '()))
                               (f2 (jref priv 'fee 0)))
                          (if (number? f2) f2 0))))))
        (make-ncm-track id title artist album dur cover artist-id album-id fee)))

    (define (take-n lst n)
      (let loop ((xs lst) (k n) (acc '()))
        (if (or (null? xs) (<= k 0))
            (reverse acc)
            (loop (cdr xs) (- k 1) (cons (car xs) acc)))))

    ;; Search songs on https://music.163.com/ with optional limit & offset pagination
    (define (ncm-search query . opt)
      (let* ((limit (if (pair? opt) (car opt) 25))
             (offset (if (and (pair? opt) (pair? (cdr opt))) (cadr opt) 0))
             (q (uri-encode query))
             (url1 (string-append "https://music.163.com/api/cloudsearch/pc?s="
                                  q "&type=1&offset=" (number->string offset)
                                  "&limit=" (number->string limit)))
             (url2 (string-append "https://music.163.com/api/search/get/web?s="
                                  q "&type=1&offset=" (number->string offset)
                                  "&limit=" (number->string limit)))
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
                  (if (and (string? u)
                           (or (and (>= (string-length u) 8)
                                    (string=? (substring u 0 7) "http://"))
                               (and (>= (string-length u) 9)
                                    (string=? (substring u 0 8) "https://"))))
                      u #f))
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

    (define (lrc-insert-sorted entry sorted)
      (cond
        ((null? sorted) (list entry))
        ((< (car entry) (caar sorted)) (cons entry sorted))
        (else (cons (car sorted) (lrc-insert-sorted entry (cdr sorted))))))

    (define (lrc-sort entries)
      (let loop ((xs entries) (acc '()))
        (if (null? xs) acc (loop (cdr xs) (lrc-insert-sorted (car xs) acc)))))

    (define (ncm-parse-lrc lrc-str)
      (if (not (string? lrc-str))
          '()
          (let loop ((lines (split-lines lrc-str)) (acc '()))
            (if (null? lines)
                (lrc-sort (reverse acc))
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

    (define (ncm-cdn-headers)
      (list (cons "User-Agent"
                  "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36")
            (cons "Referer" "https://music.163.com/")))

    ;; Fetch raw cover image bytes from CDN (omits Cookie header for security)
    (define (ncm-fetch-cover-bytes cover-url . opt-size)
      (if (or (not (string? cover-url)) (= (string-length cover-url) 0))
          #f
          (guard (exn (else #f))
            (let* ((sz (if (pair? opt-size) (car opt-size) 160))
                   (sized-url (string-append cover-url "?param="
                                             (number->string sz) "y"
                                             (number->string sz)))
                   (resp (http-get sized-url (ncm-cdn-headers))))
              (if (and resp (= (http-response-status resp) 200))
                  (let ((body (http-response-body resp)))
                    (if (bytevector? body) body #f))
                  #f)))))

    ;; Fetch album cover image and decode into a GPU image ID via libavcodec
    (define (ncm-fetch-cover-image cover-url . opt-size)
      (if (not (ui-media-available?))
          -1
          (let* ((sz (if (pair? opt-size) (car opt-size) 160))
                 (body (ncm-fetch-cover-bytes cover-url sz)))
            (if (bytevector? body)
                (ui-media-decode-image body sz sz)
                -1))))

    (define (pad2 n)
      (if (< n 10)
          (string-append "0" (number->string n))
          (number->string n)))

    (define (ncm-format-ms ms)
      (let* ((total-sec (max 0 (exact (floor (/ ms 1000.0)))))
             (m (quotient total-sec 60))
             (s (modulo total-sec 60)))
        (string-append (number->string m) ":" (pad2 s))))

    ;; ---- Authentication APIs (QR Code, SMS Captcha, Phone/Email Password)
    (define (ncm-qr-unikey)
      (let ((json (http-get-json "https://music.163.com/api/login/qrcode/unikey?type=1")))
        (if (and json (= (jref json 'code 0) 200))
            (let ((k (jref json 'unikey #f)))
              (if (and (string? k) (> (string-length k) 0)) k #f))
            #f)))

    (define (ncm-qr-url unikey)
      (string-append "https://music.163.com/login?codekey=" unikey))

    ;; Returns (list code message nickname cookie-str)
    ;; code: 800=expired, 801=waiting, 802=scanned/confirming, 803=success
    (define (ncm-qr-check unikey)
      (let ((url (string-append "https://music.163.com/api/login/qrcode/client/login?key="
                                (uri-encode unikey) "&type=1")))
        (let-values (((json cookies) (http-get-json-and-cookies url)))
          (if (not json)
              (list -1 "Network error" "" "")
              (let ((code (jref json 'code -1))
                    (msg  (let ((m (jref json 'message ""))) (if (string? m) m "")))
                    (nick (let ((n (jref json 'nickname ""))) (if (string? n) n ""))))
                (list code msg nick cookies))))))

    ;; Send SMS verification code (returns (list ok? message))
    (define (ncm-sms-send phone . opt-ctcode)
      (let* ((ct (if (pair? opt-ctcode) (car opt-ctcode) "86"))
             (url (string-append "https://music.163.com/api/sms/captcha/sent?cellphone="
                                 (uri-encode phone) "&ctcode=" (uri-encode ct)))
             (json (http-get-json url)))
        (if (not json)
            (list #f "Network error sending SMS")
            (let ((code (jref json 'code 0))
                  (msg  (let ((m (jref json 'message #f)))
                          (if (string? m) m
                              (let ((m2 (jref json 'msg "")))
                                (if (string? m2) m2 ""))))))
              (if (= code 200)
                  (list #t "验证码已发送，请查收短信")
                  (list #f (if (> (string-length msg) 0) msg
                               (string-append "发送失败 (code " (number->string code) ")"))))))))

    (define (finish-login-response json cookies)
      (if (not json)
          (list #f "网络请求失败" "" "" 0 0)
          (let ((code (jref json 'code 0))
                (msg  (let ((m (jref json 'message #f)))
                        (if (string? m) m
                            (let ((m2 (jref json 'msg "")))
                              (if (string? m2) m2 ""))))))
            (if (= code 200)
                (if (and (string? cookies) (> (string-length cookies) 8))
                    (let* ((prof (jref json 'profile '()))
                           (acct (jref json 'account '()))
                           (nick (let ((n (jref prof 'nickname "网易云用户")))
                                   (if (string? n) n "网易云用户")))
                           (uid  (let ((u (jref acct 'id 0))) (if (number? u) u 0)))
                           (vip  (let ((v (jref acct 'vipType 0))) (if (number? v) v 0))))
                      (list #t "登录成功" cookies nick vip uid))
                    (list #f "未获取到有效登录凭证，请重试或改用扫码登录" "" "" 0 0))
                (list #f
                      (if (> (string-length msg) 0) msg
                          (string-append "登录失败 (code " (number->string code) ")，如触发风控请改用扫码登录"))
                      "" "" 0 0)))))

    ;; Login with phone + SMS verification code
    ;; Returns (list ok? message cookie nickname vip-type uid)
    (define (ncm-login-captcha phone captcha . opt-ctcode)
      (let* ((ct (if (pair? opt-ctcode) (car opt-ctcode) "86"))
             (url (string-append "https://music.163.com/api/login/cellphone?phone="
                                 (uri-encode phone) "&captcha=" (uri-encode captcha)
                                 "&countrycode=" (uri-encode ct))))
        (let-values (((json cookies) (http-get-json-and-cookies url)))
          (finish-login-response json cookies))))

    ;; Login with phone/email + password (MD5 hashed per NeteaseCloudMusicApi)
    ;; Returns (list ok? message cookie nickname vip-type uid)
    (define (ncm-login-password account password . opt-ctcode)
      (let* ((ct (if (pair? opt-ctcode) (car opt-ctcode) "86"))
             (hash (md5-hex password))
             (is-email? (and (find-char account #\@ 0) #t))
             (url (if is-email?
                      (string-append "https://music.163.com/api/login?email="
                                     (uri-encode account) "&md5_password=" hash)
                      (string-append "https://music.163.com/api/login/cellphone?phone="
                                     (uri-encode account) "&md5_password=" hash
                                     "&countrycode=" (uri-encode ct)))))
        (let-values (((json cookies) (http-get-json-and-cookies url)))
          (finish-login-response json cookies))))

    ;; Query account status using current or explicit cookie.
    ;; Returns: (list uid nickname vip-type), #f (confirmed invalid session), or 'network-error.
    (define (ncm-account-status . opt-cookie)
      (let* ((hdrs (if (and (pair? opt-cookie) (string? (car opt-cookie))
                            (> (string-length (car opt-cookie)) 0))
                       (cons (cons "Cookie" (car opt-cookie)) (ncm-cdn-headers))
                       (ncm-headers)))
             (json (guard (exn (else #f))
                     (let ((resp (http-get "https://music.163.com/api/nuser/account/get" hdrs)))
                       (if (and resp (= (http-response-status resp) 200))
                           (let ((body (http-response-body resp)))
                             (string->json (if (bytevector? body) (utf8->string body) body)))
                           #f)))))
        (cond
          ((not json) 'network-error)
          ((= (jref json 'code 0) 200)
           (let* ((acct (jref json 'account '()))
                  (prof (jref json 'profile '()))
                  (uid  (jref acct 'id 0)))
             (if (and (number? uid) (> uid 0))
                 (let ((nick (let ((n (jref prof 'nickname "网易云用户")))
                               (if (string? n) n "网易云用户")))
                       (vip  (let ((v (jref acct 'vipType 0)))
                               (if (number? v) v 0))))
                   (list uid nick vip))
                 #f)))
          (else #f))))

    ;; ---- Personal Library, Playlists, Daily Rec, Personal FM & Similar ----
    ;; Fetch list of liked song IDs for uid
    (define (ncm-user-likelist uid)
      (if (or (not (number? uid)) (<= uid 0))
          '()
          (let ((json (http-get-json (string-append "https://music.163.com/api/song/like/get?uid="
                                                    (number->string uid)))))
            (if (and json (= (jref json 'code 0) 200))
                (vec->list-safe (jref json 'ids #()))
                '()))))

    ;; Cloud like / unlike a track (returns #t on success)
    (define (ncm-like-song song-id like?)
      (let* ((url (string-append "https://music.163.com/api/radio/like?trackId="
                                 (number->string song-id)
                                 "&like=" (if like? "true" "false")))
             (json (http-get-json url)))
        (and json (= (jref json 'code 0) 200) #t)))

    ;; Fetch user playlists: list of (list id name cover-url track-count creator-uid)
    (define (ncm-user-playlists uid . opt)
      (if (or (not (number? uid)) (<= uid 0))
          '()
          (let* ((limit (if (pair? opt) (car opt) 30))
                 (offset (if (and (pair? opt) (pair? (cdr opt))) (cadr opt) 0))
                 (url (string-append "https://music.163.com/api/user/playlist?uid="
                                     (number->string uid)
                                     "&limit=" (number->string limit)
                                     "&offset=" (number->string offset)))
                 (json (http-get-json url)))
            (if (and json (= (jref json 'code 0) 200))
                (let ((pls (vec->list-safe (jref json 'playlist #()))))
                  (map (lambda (pl)
                         (let* ((cr (jref pl 'creator '()))
                                (cid (jref cr 'userId 0)))
                           (list (jref pl 'id 0)
                                 (jref pl 'name "Playlist")
                                 (jref pl 'coverImgUrl "")
                                 (jref pl 'trackCount 0)
                                 (if (number? cid) cid 0))))
                       pls))
                '()))))

    ;; Add a track to one of the user's playlists (returns #t on success)
    (define (ncm-playlist-add-track pid track-id)
      (let* ((url (string-append "https://music.163.com/api/playlist/manipulate/tracks?op=add&pid="
                                 (number->string pid)
                                 "&tracks=%5B" (number->string track-id) "%5D"))
             (json (http-get-json url)))
        (and json (or (= (jref json 'code 0) 200) (= (jref json 'status 0) 200)) #t)))

    ;; Followed artists: list of (list id name info count cover-url)
    (define (ncm-sub-artists . opt)
      (let* ((limit (if (pair? opt) (car opt) 30))
             (offset (if (and (pair? opt) (pair? (cdr opt))) (cadr opt) 0))
             (url (string-append "https://music.163.com/api/artist/sublist?limit="
                                 (number->string limit) "&offset=" (number->string offset)))
             (json (http-get-json url)))
        (if (and json (= (jref json 'code 0) 200))
            (map (lambda (a)
                   (let ((ac (jref a 'albumSize 0)))
                     (list (jref a 'id 0)
                           (jref a 'name "Artist")
                           (string-append (number->string ac) " 专辑")
                           (jref a 'mvSize 0)
                           (jref a 'picUrl (jref a 'img1v1Url "")))))
                 (vec->list-safe (jref json 'data #())))
            '())))

    ;; Saved albums: list of (list id name artist-id artist-name cover-url track-count)
    (define (ncm-sub-albums . opt)
      (let* ((limit (if (pair? opt) (car opt) 30))
             (offset (if (and (pair? opt) (pair? (cdr opt))) (cadr opt) 0))
             (url (string-append "https://music.163.com/api/album/sublist?limit="
                                 (number->string limit) "&offset=" (number->string offset)))
             (json (http-get-json url)))
        (if (and json (= (jref json 'code 0) 200))
            (map (lambda (al)
                   (let* ((ars (vec->list-safe (jref al 'artists #())))
                          (ar0 (if (pair? ars) (car ars) '())))
                     (list (jref al 'id 0)
                           (jref al 'name "Album")
                           (jref ar0 'id 0)
                           (jref ar0 'name "Artist")
                           (jref al 'picUrl "")
                           (jref al 'size 0))))
                 (vec->list-safe (jref json 'data #())))
            '())))

    ;; Daily Recommended Songs (每日推荐; falls back to soaring chart if logged out)
    (define (ncm-daily-recommend)
      (let ((json (http-get-json "https://music.163.com/api/v3/discovery/recommend/songs")))
        (if (and json (= (jref json 'code 0) 200))
            (let* ((data (jref json 'data '()))
                   (songs (vec->list-safe (jref data 'dailySongs #()))))
              (if (pair? songs)
                  (map parse-song-obj songs)
                  (ncm-playlist ncm-chart-soaring 30)))
            (ncm-playlist ncm-chart-soaring 30))))

    ;; Personal FM / Radar Radio (私人 FM / 雷达; falls back to new chart if logged out)
    (define (ncm-personal-fm)
      (let ((json (http-get-json "https://music.163.com/api/v1/radio/get")))
        (if (and json (= (jref json 'code 0) 200))
            (let ((songs (vec->list-safe (jref json 'data #()))))
              (if (pair? songs)
                  (map parse-song-obj songs)
                  (ncm-playlist ncm-chart-new 20)))
            (ncm-playlist ncm-chart-new 20))))

    ;; Similar songs for immersive discovery ("More Like This")
    (define (ncm-similar-songs track-id)
      (if (or (not (number? track-id)) (<= track-id 0))
          '()
          (let ((json (http-get-json (string-append "https://music.163.com/api/v1/discovery/simiSong?songid="
                                                    (number->string track-id)))))
            (if (and json (= (jref json 'code 0) 200))
                (map parse-song-obj (vec->list-safe (jref json 'songs #())))
                '()))))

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
