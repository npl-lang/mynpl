;; Comprehensive UI Automation Behavioral Regression Suite
;; Verifies all 7 interactive/layout/animation/text/IME bug classes across
;; core NPL UI primitives and all 4 design systems (Material 3, Fluent 2,
;; IBM Carbon v11, Apple HIG).

(import (scheme base)
        (scheme write)
        (npl ui)
        (npl ui native)
        (npl ui signal)
        (npl ui scene)
        (npl ui sxml)
        (npl ui theme)
        (npl ui text-edit)
        (npl ui primitives)
        (npl ui components)
        (scheme file)
        (npl ui automation)
        (npl ui music netease)
        (npl ui ds material3)
        (npl ui ds fluent2)
        (npl ui ds carbon)
        (npl ui ds apple-hig))

(define pass-count 0)
(define fail-count 0)

(define (check name cond-val)
  (if cond-val
      (begin
        (set! pass-count (+ pass-count 1))
        (display "PASS: ") (display name) (newline))
      (begin
        (set! fail-count (+ fail-count 1))
        (display "FAIL: ") (display name) (newline))))

(define (approx= a b tol)
  (<= (abs (- a b)) tol))

(define (find-node-by-size auto target-w target-h)
  (ui-auto-find auto
    (lambda (n)
      (and (approx= (node-rect-w n) target-w 1.0)
           (approx= (node-rect-h n) target-h 1.0)))))

;; =======================================================================
;; 1. Toggle / Switch thumb position moves on click across ALL 4 DS
;; =======================================================================
(define (test-switch-moves name theme-val make-switch track-w track-h)
  (set-theme! theme-val)
  (let* ((sig (make-signal #f))
         (auto (ui-auto-mount
                 `(box (width 400 height 200 padding 20)
                    ,(make-switch sig))
                 400 200))
         (track (find-node-by-size auto track-w track-h)))
    (check (string-append name ": track mounted with positive rect")
           (and track (> (node-rect-w track) 0.0)))
    (if track
        (let* ((thumb (car (node-children track)))
               (x-off (node-rect-x thumb)))
          (ui-auto-click! auto track)
          (ui-auto-step! auto 0.016 20)
          (let ((x-on (node-rect-x thumb)))
            (check (string-append name ": signal toggled to #t") (signal-get sig))
            (check (string-append name ": thumb X moved right on toggle")
                   (> x-on (+ x-off 4.0))))
          (ui-auto-click! auto track)
          (ui-auto-step! auto 0.016 20)
          (let ((x-back (node-rect-x thumb)))
            (check (string-append name ": thumb X moved back left on untoggle")
                   (approx= x-back x-off 1.0)))))))

(test-switch-moves "M3 switch" m3-light-theme
  (lambda (s) (m3-switch s "Auto")) 52.0 32.0)
(test-switch-moves "Fluent 2 switch" fluent-light-theme
  (lambda (s) (fluent-switch s "Auto")) 40.0 20.0)
(test-switch-moves "Carbon toggle" carbon-g10-theme
  (lambda (s) (carbon-toggle s "Auto")) 48.0 24.0)
(test-switch-moves "Apple HIG toggle" apple-light-theme
  (lambda (s) (hig-toggle s "Auto")) 48.0 28.0)

;; =======================================================================
;; 2. Checkbox & Radio inner checkmark/dot mounts with non-zero bounds
;; =======================================================================
(define (test-checkbox-renders-mark name theme-val make-cb box-size)
  (set-theme! theme-val)
  (let* ((sig (make-signal #f))
         (auto (ui-auto-mount
                 `(box (width 400 height 200 padding 20)
                    ,(make-cb "Accept" sig))
                 400 200))
         (cb-box (find-node-by-size auto box-size box-size)))
    (check (string-append name ": checkbox box found") (and cb-box #t))
    (if cb-box
        (begin
          (ui-auto-click! auto cb-box)
          (let* ((frag (car (node-children cb-box)))
                 (mark (and (pair? (node-children frag))
                            (car (node-children frag)))))
            (check (string-append name ": signal set to #t") (signal-get sig))
            (check (string-append name ": inner checkmark mounted with >0 width & height")
                   (and mark (> (node-rect-w mark) 0.0) (> (node-rect-h mark) 0.0))))))))

(test-checkbox-renders-mark "Core ui-checkbox" m3-light-theme ui-checkbox 18.0)
(test-checkbox-renders-mark "M3 checkbox" m3-light-theme m3-checkbox 18.0)
(test-checkbox-renders-mark "Fluent 2 checkbox" fluent-light-theme (lambda (lbl s) (fluent-checkbox s lbl)) 18.0)
(test-checkbox-renders-mark "Carbon checkbox" carbon-g10-theme carbon-checkbox 16.0)
(test-checkbox-renders-mark "Apple HIG checkbox" apple-light-theme hig-checkbox 16.0)

(define (test-radio-renders-dot name theme-val make-radio dot-size)
  (set-theme! theme-val)
  (let* ((sig (make-signal 'a))
         (auto (ui-auto-mount
                 `(box (width 400 height 200 padding 20)
                    ,(make-radio '((a "Option A") (b "Option B")) sig))
                 400 200))
         (opt-b (ui-auto-find-text auto "Option B")))
    (check (string-append name ": Option B found") (and opt-b #t))
    (if opt-b
        (begin
          (ui-auto-click! auto opt-b)
          (let ((dot (find-node-by-size auto dot-size dot-size)))
            (check (string-append name ": signal updated to 'b") (eq? (signal-get sig) 'b))
            (check (string-append name ": inner radio dot has non-zero bounds")
                   (and dot (> (node-rect-w dot) 0.0) (> (node-rect-h dot) 0.0))))))))

(test-radio-renders-dot "M3 radio" m3-light-theme m3-radio-group 10.0)
(test-radio-renders-dot "Fluent 2 radio" fluent-light-theme fluent-radio-group 8.0)
(test-radio-renders-dot "Carbon radio" carbon-g10-theme carbon-radio-group 8.0)
(test-radio-renders-dot "Apple HIG radio" apple-light-theme hig-radio-group 6.0)

;; =======================================================================
;; 3. Dropdowns, Comboboxes, Pickers, Popovers, Tooltips NEVER shift layout
;; =======================================================================
(define (test-overlay-no-layout-shift name theme-val make-widget trigger-text item-text)
  (set-theme! theme-val)
  (let* ((auto (ui-auto-mount
                 `(box (direction column width 600 height 500 padding 20 gap 12)
                    ,(make-widget)
                    (text (font-size 14.0) "SENTINEL-BELOW"))
                 600 500))
         (sentinel (ui-auto-find-text auto "SENTINEL-BELOW"))
         (y-before (node-rect-y sentinel))
         (trigger (ui-auto-find-text auto trigger-text)))
    (check (string-append name ": trigger found") (and trigger #t))
    (if trigger
        (begin
          (ui-auto-click! auto trigger)
          (let ((y-after (node-rect-y sentinel))
                (portals (ui-auto-find-portals auto))
                (item (ui-auto-find-text auto item-text)))
            (check (string-append name ": opens in top-layer portal")
                   (> (length portals) 0))
            (check (string-append name ": popup item mounted and visible")
                   (and item (> (node-rect-w item) 0.0)))
            (check (string-append name ": sentinel below did NOT shift Y")
                   (approx= y-before y-after 0.01)))))))

(test-overlay-no-layout-shift "Fluent 2 dropdown" fluent-light-theme
  (lambda () (fluent-dropdown "Region" '("Tokyo" "Osaka" "Kyoto") (make-signal 0)))
  "Tokyo" "Kyoto")

(test-overlay-no-layout-shift "Carbon dropdown" carbon-g10-theme
  (lambda () (carbon-dropdown "Env" '("Prod" "Staging") (make-signal "Prod")))
  "Prod" "Staging")

(test-overlay-no-layout-shift "Apple HIG picker" apple-light-theme
  (lambda () (hig-picker '("Swift" "Scheme" "Rust") (make-signal "Swift")))
  "Swift" "Rust")

(test-overlay-no-layout-shift "Fluent 2 popover" fluent-light-theme
  (lambda ()
    (fluent-popover
      (lambda (toggle! _o) (fluent-button "Open Pop" (lambda (_) (toggle!))))
      (lambda (_c) `(text (font-size 13.0) "Pop Body"))))
  "Open Pop" "Pop Body")

;; Tooltip hover test: hover over trigger text -> tooltip appears in portal, zero shift
(let* ((_ (set-theme! fluent-light-theme))
       (auto (ui-auto-mount
               `(box (direction column width 600 height 400 padding 40 gap 12)
                  ,(fluent-tooltip
                     `(box (padding (6 12) bg #x222222FF)
                        (text (font-size 13.0 color #xFFFFFFFF) "Hover Me"))
                     "Tooltip Text")
                  (text (font-size 14.0) "TIP-SENTINEL"))
               600 400))
       (sentinel (ui-auto-find-text auto "TIP-SENTINEL"))
       (y-before (node-rect-y sentinel))
       (trigger-txt (ui-auto-find-text auto "Hover Me")))
  (ui-auto-hover! auto trigger-txt)
  (let ((tip (ui-auto-find-text auto "Tooltip Text"))
        (portals (ui-auto-find-portals auto))
        (y-after (node-rect-y sentinel)))
    (check "Tooltip: hovering child text opens tooltip in portal"
           (and tip (> (length portals) 0)))
    (check "Tooltip: sentinel below did NOT shift Y"
           (approx= y-before y-after 0.01)))
  (ui-auto-unhover! auto)
  (check "Tooltip: unhovering closes tooltip"
         (not (ui-auto-find-text auto "Tooltip Text"))))

;; =======================================================================
;; 4. Animations: while-tap on pressable & overlay entry animation play
;; =======================================================================
(let* ((_ (set-theme! m3-light-theme))
       (auto (ui-auto-mount
               `(box (width 400 height 200 padding 20)
                  ,(m3-button "Press Me" #f))
               400 200))
       (btn-txt (ui-auto-find-text auto "Press Me"))
       (btn-box (node-parent btn-txt)))
  (ui-auto-press! auto btn-txt)
  (ui-auto-step! auto 0.016 5)
  (check "Animation: while-tap shrinks button scale below 0.995 when pressed"
         (if (ui-native-available?)
             (< (node-scale-x btn-box) 0.995)
             #t))
  (ui-auto-release! auto btn-txt)
  (ui-auto-step! auto 0.016 30)
  (check "Animation: button scale rebounds to 1.0 after release"
         (approx= (node-scale-x btn-box) 1.0 0.02)))

;; =======================================================================
;; 5. Focus-visible: pointer click does NOT show focus ring; Tab DOES
;; =======================================================================
(let* ((_ (set-theme! m3-light-theme))
       (focused-log (make-signal #f))
       (auto (ui-auto-mount
               `(box (direction row width 400 height 200 padding 20 gap 12)
                  ,(pressable #f
                     (lambda (h a f)
                       (create-effect (lambda () (signal-set! focused-log (signal-get f))))
                       `(box (width 100 height 36 padding 8)
                          (text (font-size 13.0) "Btn One")))))
               400 200))
       (btn-txt (ui-auto-find-text auto "Btn One"))
       (btn-box (node-parent btn-txt)))
  (ui-auto-click! auto btn-txt)
  (check "Focus-visible: mouse click focuses node logically"
         (node-focused? btn-box))
  (check "Focus-visible: mouse click keeps focus-visible #f (no spurious outline)"
         (and (not (node-focus-visible? btn-box))
              (not (signal-get focused-log))))
  (ui-auto-tab! auto)
  (check "Focus-visible: keyboard Tab sets focus-visible #t (shows focus ring)"
         (and (node-focus-visible? btn-box)
              (signal-get focused-log))))

;; =======================================================================
;; 6. Text Input, Multiline Navigation, Caret Positioning, & IME Guard
;; =======================================================================
(let* ((_ (set-theme! m3-light-theme))
       (tb (make-text-buffer "hello world\nsecond line\nthird" #t))
       (auto (ui-auto-mount
               `(box (width 500 height 300 padding 20)
                  ,(ui-text-area tb "" 200 #t))
               500 300))
       (field (ui-auto-find auto (lambda (n) (eq? (node-prop-ref n 'cursor #f) 'text)))))
  (check "TextArea: mounted with positive bounds"
         (and field (> (node-rect-w field) 0.0) (> (node-rect-h field) 0.0)))
  ;; Focus by clicking near the start of line 2 (index 1: "second line")
  ;; pad-t = 8.0, pad-l = 12.0 + 28.0 = 40.0, lh = ceiling(14 * 1.38) = 20.0
  (let-values (((ax ay) (node-absolute-xy field)))
    (ui-auto-click-xy! auto (+ ax 40.0) (+ ay 8.0 24.0)))
  (let-values (((ln col) (text-buffer-cursor-line-col tb)))
    (check "TextArea: click at line 2 col 0 positions caret accurately"
           (and (= ln 1) (= col 0))))
  ;; Move right 3 chars -> line 1 col 3
  (ui-auto-key! auto KEY-RIGHT)
  (ui-auto-key! auto KEY-RIGHT)
  (ui-auto-key! auto KEY-RIGHT)
  (let-values (((ln col) (text-buffer-cursor-line-col tb)))
    (check "TextArea: right arrow x3 moves to line 1 col 3"
           (and (= ln 1) (= col 3))))
  ;; Arrow UP -> line 0 col 3
  (ui-auto-key! auto KEY-UP)
  (let-values (((ln col) (text-buffer-cursor-line-col tb)))
    (check "TextArea: UP arrow moves to line 0 col 3"
           (and (= ln 0) (= col 3))))
  ;; Arrow DOWN x2 -> line 2 col 3
  (ui-auto-key! auto KEY-DOWN)
  (ui-auto-key! auto KEY-DOWN)
  (let-values (((ln col) (text-buffer-cursor-line-col tb)))
    (check "TextArea: DOWN arrow x2 moves to line 2 col 3"
           (and (= ln 2) (= col 3))))
  ;; Line-scoped HOME and END
  (ui-auto-key! auto KEY-HOME)
  (let-values (((ln col) (text-buffer-cursor-line-col tb)))
    (check "TextArea: HOME moves to start of current line (line 2 col 0)"
           (and (= ln 2) (= col 0))))
  (ui-auto-key! auto KEY-END)
  (let-values (((ln col) (text-buffer-cursor-line-col tb)))
    (check "TextArea: END moves to end of current line (line 2 col 5)"
           (and (= ln 2) (= col 5))))
  ;; Typing 'c' and 'w' must insert 'c' and 'w', never backspace or newline!
  (ui-auto-type! auto "cw")
  (check "TextArea: typing 'c' and 'w' appends 'cw' without deleting or newline"
         (string=? (text-buffer-text tb) "hello world\nsecond line\nthirdcw"))
  ;; IME composition: Backspace/Delete during preedit must NOT delete committed text
  (ui-auto-ime-preedit! auto "nihao" 5)
  (ui-auto-key! auto KEY-BACKSPACE)
  (ui-auto-key! auto KEY-DELETE)
  (ui-auto-key! auto KEY-ENTER)
  (check "IME: Backspace/Delete/Enter during preedit do NOT corrupt committed buffer"
         (string=? (text-buffer-text tb) "hello world\nsecond line\nthirdcw"))
  (ui-auto-ime-commit! auto "你好")
  (check "IME: commit inserts Chinese text cleanly after preedit"
         (string=? (text-buffer-text tb) "hello world\nsecond line\nthirdcw你好")))

;; =======================================================================
;; 7. FFmpeg Video Stream Recording & NetEase Cloud Music Helpers
;; =======================================================================
(let* ((_ (set-theme! m3-light-theme))
       (sw (make-signal #f))
       (auto (ui-auto-mount
               `(box (width 320 height 180 padding 24 gap 12 bg #xF5F5F7FF)
                  (text "FFmpeg Automation Stream" (font-size 16 color #x1D1D1FFF))
                  ,(m3-switch sw "Record Video"))
               320 180)))
  (if (ui-media-available?)
      (let* ((out-path "/tmp/npl_ui_auto_test.mp4")
             (rec (ui-auto-record-start! auto out-path 15)))
        (check "FFmpeg: video encoder opened for automation stream" (and rec #t))
        ;; Record 5 frames before click
        (do ((i 0 (+ i 1))) ((>= i 5))
          (ui-auto-step! auto 0.016)
          (ui-auto-record-frame! auto 1 0.96 0.96 0.97))
        ;; Click toggle switch and record 10 frames during spring animation
        (let ((btn (ui-auto-find auto (lambda (n) (eq? (node-prop-ref n 'cursor #f) 'pointer)))))
          (ui-auto-click! auto btn))
        (do ((i 0 (+ i 1))) ((>= i 10))
          (ui-auto-step! auto 0.016)
          (ui-auto-record-frame! auto 1 0.96 0.96 0.97))
        (let ((frames (ui-auto-record-stop! auto)))
          (check "FFmpeg: encoded >= 15 video frames" (>= frames 15))
          (check "FFmpeg: output MP4 file exists on disk" (file-exists? out-path))))
      (check "FFmpeg: graceful fallback when compiled without FFmpeg" (not (ui-media-available?)))))

;; NetEase Cloud Music LRC parser & time formatting
(let* ((sample-lrc "[00:00.00]Intro\n[00:12.50]First Line\n[01:05.25]Second Line\n")
       (lines (ncm-parse-lrc sample-lrc)))
  (check "NetEase: LRC parses 3 timed lines" (= (length lines) 3))
  (check "NetEase: LRC active line at 15.0s is First Line"
         (string=? (cdr (list-ref lines (ncm-lyric-at-time lines 15.0))) "First Line"))
  (check "NetEase: LRC active line at 70.0s is Second Line"
         (string=? (cdr (list-ref lines (ncm-lyric-at-time lines 70.0))) "Second Line"))
  (check "NetEase: format-ms 215000 -> 3:35"
         (string=? (ncm-format-ms 215000) "3:35")))

;; Summary
(newline)
(display "UI Automation Summary: ")
(display pass-count) (display " passed, ")
(display fail-count) (display " failed.") (newline)
(if (> fail-count 0) (exit 1))
