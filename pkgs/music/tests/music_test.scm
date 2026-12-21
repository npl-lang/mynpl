(import (scheme base)
        (npl test)
        (npl ui music netease)
        (npl ui music qrcode))

(test-begin "npl-ui-music")

(test-group "netease LRC parser and time formatting"
  (let* ((sample-lrc "[00:00.00]Intro\n[00:12.50]First Line\n[01:05.25]Second Line\n")
         (lines (ncm-parse-lrc sample-lrc)))
    (test-equal "LRC parses 3 timed lines" 3 (length lines))
    (test-equal "LRC active line at 15.0s is First Line"
                "First Line" (cdr (list-ref lines (ncm-lyric-at-time lines 15.0))))
    (test-equal "LRC active line at 70.0s is Second Line"
                "Second Line" (cdr (list-ref lines (ncm-lyric-at-time lines 70.0))))
    (test-equal "format-ms 215000 -> 3:35" "3:35" (ncm-format-ms 215000))))

(test-end "npl-ui-music")
(finish-tests "npl-ui-music")
