;; NPL UI — Four Design Systems Showcase
;; Demonstrates Material Design 3, Microsoft Fluent 2, IBM Carbon v11, and
;; Apple Human Interface Guidelines running on NPL UI (wgpu-native, 120Hz).
;;
;; Interactive run:
;;   NPL_NATIVE_LINK=shared npl --locked run design-systems-showcase
;; Headless PNG render:
;;   NPL_NATIVE_LINK=shared npl --locked run design-systems-showcase --ds m3 --headless-png m3.png
;;   NPL_NATIVE_LINK=shared npl --locked run design-systems-showcase --ds fluent2 --headless-png fluent2.png
;;   NPL_NATIVE_LINK=shared npl --locked run design-systems-showcase --ds carbon --headless-png carbon.png
;;   NPL_NATIVE_LINK=shared npl --locked run design-systems-showcase --ds apple --headless-png apple.png

(import (scheme base)
        (scheme file)
        (scheme inexact)
        (scheme process-context)
        (scheme write)
        (npl ui)
        (npl ui native)
        (npl ui scene)
        (npl ui anim)
        (npl ui theme)
        (npl ui text-edit)
        (npl ui ds material3)
        (npl ui ds fluent2)
        (npl ui ds carbon)
        (npl ui ds apple-hig))

;; ---- Minimal zero-dependency stored-deflate PNG writer ----------------
(define crc32-tables #f)
(define (ensure-crc32-tables!)
  (if (not crc32-tables)
      (let ((xor8 (make-bytevector 65536 0))
            (t0 (make-bytevector 256 0))
            (t1 (make-bytevector 256 0))
            (t2 (make-bytevector 256 0))
            (t3 (make-bytevector 256 0)))
        (let a-loop ((a 0))
          (if (< a 256)
              (let b-loop ((b 0))
                (if (< b 256)
                    (let x-loop ((aa a) (bb b) (m 1) (acc 0))
                      (if (>= m 256)
                          (begin
                            (bytevector-u8-set! xor8 (+ (* a 256) b) acc)
                            (b-loop (+ b 1)))
                          (x-loop (quotient aa 2) (quotient bb 2) (* m 2)
                                  (+ acc (if (= (modulo aa 2) (modulo bb 2)) 0 m)))))
                    (a-loop (+ a 1))))))
        (let i-loop ((i 0))
          (if (< i 256)
              (let bit ((k 0) (v i))
                (if (= k 8)
                    (begin
                      (bytevector-u8-set! t0 i (modulo v 256))
                      (bytevector-u8-set! t1 i (modulo (quotient v 256) 256))
                      (bytevector-u8-set! t2 i (modulo (quotient v 65536) 256))
                      (bytevector-u8-set! t3 i (modulo (quotient v 16777216) 256))
                      (i-loop (+ i 1)))
                    (let ((odd (= (modulo v 2) 1))
                          (h (quotient v 2)))
                      (bit (+ k 1)
                           (if odd
                               (let ((b0 (bytevector-u8-ref xor8 (+ (* (modulo h 256) 256) #x20)))
                                     (b1 (bytevector-u8-ref xor8 (+ (* (modulo (quotient h 256) 256) 256) #x83)))
                                     (b2 (bytevector-u8-ref xor8 (+ (* (modulo (quotient h 65536) 256) 256) #xB8)))
                                     (b3 (bytevector-u8-ref xor8 (+ (* (modulo (quotient h 16777216) 256) 256) #xED))))
                                 (+ b0 (* b1 256) (* b2 65536) (* b3 16777216)))
                               h)))))))
        (set! crc32-tables (vector xor8 t0 t1 t2 t3))))
  crc32-tables)

(define (crc32-bytes bv start len)
  (let* ((tbl (ensure-crc32-tables!))
         (xor8 (vector-ref tbl 0))
         (t0 (vector-ref tbl 1))
         (t1 (vector-ref tbl 2))
         (t2 (vector-ref tbl 3))
         (t3 (vector-ref tbl 4))
         (end (+ start len)))
    (let loop ((i start) (c0 255) (c1 255) (c2 255) (c3 255))
      (if (>= i end)
          (+ (- 255 c0)
             (* (- 255 c1) 256)
             (* (- 255 c2) 65536)
             (* (- 255 c3) 16777216))
          (let* ((idx (bytevector-u8-ref xor8 (+ (* c0 256) (bytevector-u8-ref bv i))))
                 (nc0 (bytevector-u8-ref xor8 (+ (* c1 256) (bytevector-u8-ref t0 idx))))
                 (nc1 (bytevector-u8-ref xor8 (+ (* c2 256) (bytevector-u8-ref t1 idx))))
                 (nc2 (bytevector-u8-ref xor8 (+ (* c3 256) (bytevector-u8-ref t2 idx))))
                 (nc3 (bytevector-u8-ref t3 idx)))
            (loop (+ i 1) nc0 nc1 nc2 nc3))))))

(define (write-be32 port n)
  (write-u8 (modulo (quotient n 16777216) 256) port)
  (write-u8 (modulo (quotient n 65536) 256) port)
  (write-u8 (modulo (quotient n 256) 256) port)
  (write-u8 (modulo n 256) port))

(define (write-png-chunk port type-str data)
  (let* ((len (bytevector-length data))
         (tb (string->utf8 type-str))
         (buf (make-bytevector (+ 4 len) 0)))
    (bytevector-copy! buf 0 tb 0 4)
    (bytevector-copy! buf 4 data 0 len)
    (write-be32 port len)
    (write-bytevector buf port)
    (write-be32 port (crc32-bytes buf 0 (+ 4 len)))))

(define (write-headless-png path pw ph rgba)
  (let* ((row-bytes (+ 1 (* pw 4)))
         (raw (make-bytevector (* ph row-bytes) 0)))
    (let loop ((y 0))
      (if (< y ph)
          (begin
            (bytevector-u8-set! raw (* y row-bytes) 0)
            (bytevector-copy! raw (+ (* y row-bytes) 1)
                              rgba (* y pw 4) (* (+ y 1) pw 4))
            (loop (+ y 1)))))
    (let ((adler
           (let loop ((i 0) (s1 1) (s2 0))
             (if (>= i (bytevector-length raw))
                 (+ (* s2 65536) s1)
                 (let* ((ns1 (modulo (+ s1 (bytevector-u8-ref raw i)) 65521))
                        (ns2 (modulo (+ s2 ns1) 65521)))
                   (loop (+ i 1) ns1 ns2))))))
      (let* ((total (bytevector-length raw))
             (blocks (max 1 (quotient (+ total 65534) 65535)))
             (zlen (+ 2 (* blocks 5) total 4))
             (zbuf (make-bytevector zlen 0)))
        (bytevector-u8-set! zbuf 0 #x78)
        (bytevector-u8-set! zbuf 1 #x01)
        (let loop ((off 0) (zoff 2))
          (if (< off total)
              (let* ((chunk (min 65535 (- total off)))
                     (last? (>= (+ off chunk) total))
                     (nlen (- 65535 chunk)))
                (bytevector-u8-set! zbuf zoff (if last? 1 0))
                (bytevector-u8-set! zbuf (+ zoff 1) (modulo chunk 256))
                (bytevector-u8-set! zbuf (+ zoff 2) (quotient chunk 256))
                (bytevector-u8-set! zbuf (+ zoff 3) (modulo nlen 256))
                (bytevector-u8-set! zbuf (+ zoff 4) (quotient nlen 256))
                (bytevector-copy! zbuf (+ zoff 5) raw off (+ off chunk))
                (loop (+ off chunk) (+ zoff 5 chunk)))))
        (let ((tail (- zlen 4)))
          (bytevector-u8-set! zbuf tail (modulo (quotient adler 16777216) 256))
          (bytevector-u8-set! zbuf (+ tail 1) (modulo (quotient adler 65536) 256))
          (bytevector-u8-set! zbuf (+ tail 2) (modulo (quotient adler 256) 256))
          (bytevector-u8-set! zbuf (+ tail 3) (modulo adler 256)))
        (let ((port (open-binary-output-file path))
              (ihdr (make-bytevector 13 0)))
          (write-bytevector #u8(137 80 78 71 13 10 26 10) port)
          (bytevector-u8-set! ihdr 0 (modulo (quotient pw 16777216) 256))
          (bytevector-u8-set! ihdr 1 (modulo (quotient pw 65536) 256))
          (bytevector-u8-set! ihdr 2 (modulo (quotient pw 256) 256))
          (bytevector-u8-set! ihdr 3 (modulo pw 256))
          (bytevector-u8-set! ihdr 4 (modulo (quotient ph 16777216) 256))
          (bytevector-u8-set! ihdr 5 (modulo (quotient ph 65536) 256))
          (bytevector-u8-set! ihdr 6 (modulo (quotient ph 256) 256))
          (bytevector-u8-set! ihdr 7 (modulo ph 256))
          (bytevector-u8-set! ihdr 8 8)
          (bytevector-u8-set! ihdr 9 6)
          (write-png-chunk port "IHDR" ihdr)
          (write-png-chunk port "IDAT" zbuf)
          (write-png-chunk port "IEND" #u8())
          (close-port port))))))

;; ---- Theme Resolver ---------------------------------------------------
(define (apply-ds-theme! ds mode)
  (scene-corner-style! (if (eq? ds 'apple) 'continuous 'circular))
  (set-theme!
    (cond
      ((eq? ds 'm3)      (if (eq? mode 'light) m3-light-theme m3-dark-theme))
      ((eq? ds 'fluent2) (if (eq? mode 'light) fluent-light-theme fluent-dark-theme))
      ((eq? ds 'carbon)  (if (eq? mode 'light) carbon-g10-theme carbon-g100-theme))
      ((eq? ds 'apple)   (if (eq? mode 'light) apple-light-theme apple-dark-theme))
      (else m3-dark-theme))))

;; =======================================================================
;; 1. Material Design 3 View
;; =======================================================================
(define (build-m3-view mode-sig)
  (let ((nav-idx (make-signal 0))
        (tab-idx (make-signal 0))
        (seg-idx (make-signal 1))
        (c-tokens (make-signal #t))
        (c-motion (make-signal #t))
        (c-ripple (make-signal #f))
        (c-grid (make-signal #t))
        (c-a11y (make-signal #f))
        (c-dynamic (make-signal #t))
        (sw-dynamic (make-signal #t))
        (sw-haptics (make-signal #f))
        (progress (make-signal 0.72))
        (slider-val (make-signal 0.68))
        (dlg-open (make-signal #f))
        (name-buf (make-text-buffer "Material You Workspace"))
        (snack-msg (make-signal "Palette #6750A4 synced")))
    `(box (direction column flex 1 bg ,(lambda () (theme-token 'bg)))
       (box (direction row flex 1)
       ;; Canonical M3 Navigation Rail + FAB
       ,(m3-nav-rail
          (list (list 11 "Spaces")
                (list 10 "Tokens")
                (list 19 "Export")
                (list 20 "Motion"))
          nav-idx
          (m3-fab 7 (lambda (_) (signal-set! snack-msg "Created tonal component"))))

       ;; Main M3 Workspace
       (box (direction column flex 1)
         ,(m3-top-app-bar "Material Design 3"
            (m3-button "Reset"
                       (lambda (_) (signal-set! progress 0.45))
                       'text)
            (m3-button (if (eq? (signal-get mode-sig) 'dark) "Light" "Dark")
                       (lambda (_)
                         (signal-update! mode-sig
                           (lambda (m) (if (eq? m 'dark) 'light 'dark))))
                       'tonal)
            (m3-button "Publish"
                       (lambda (_) (signal-set! dlg-open #t))
                       'filled))

         ;; Primary Tabs with sliding layout-id indicator
         (box (padding (0 18))
           ,(m3-tabs '("Overview" "Tokens" "Motion" "Components") tab-idx))

         ;; Content area (2-column List-Detail / Adaptive Cards)
         (box (direction row flex 1 padding 18 gap 16)
           ;; Left Column
           (box (direction column flex 1 gap 14)
             ;; Segmented button + progress
             ,(m3-card 'elevated
                `(text (font-size 15.0 weight 600 color ,(lambda () (theme-token 'text)))
                       "Tonal Elevation & Emphasized Motion")
                `(text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                       "Cubic-bezier(0.05, 0.7, 0.1, 1.0) · Pointer-origin Ripple · Seed #6750A4")
                (m3-segmented-button '("Day" "Week" "Month" "Year") seg-idx)
                `(box (direction column gap 6)
                   (box (direction row justify space-between)
                     (text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                           "Design Token Coverage")
                     (text (font-size 12.0 weight 600 color ,(lambda () (theme-token 'accent)))
                           "72%"))
                   ,(m3-progress-linear progress))
                `(box (direction row gap 10 align center)
                   ,(m3-button "Filled" (lambda (_) (signal-set! snack-msg "Filled action")) 'filled)
                   ,(m3-button "Tonal" (lambda (_) (signal-set! snack-msg "Tonal action")) 'tonal)
                   ,(m3-button "Outlined" (lambda (_) (signal-set! snack-msg "Outlined action")) 'outlined)
                   ,(m3-button "Text" (lambda (_) (signal-set! snack-msg "Text action")) 'text)))

             ;; Wrapping Filter Chips (uses newly added LAYOUT_FLEX_WRAP)
             ,(m3-card 'filled
                `(text (font-size 14.0 weight 600 color ,(lambda () (theme-token 'text)))
                       "Adaptive Filter Chips (flex-wrap flow)")
                (m3-chip-group
                   (m3-chip "Tonal Surfaces" c-tokens (lambda (_) (signal-update! c-tokens not)))
                   (m3-chip "Emphasized Easing" c-motion (lambda (_) (signal-update! c-motion not)))
                   (m3-chip "State Layer Ripple" c-ripple (lambda (_) (signal-update! c-ripple not)))
                   (m3-chip "12-Col Grid" c-grid (lambda (_) (signal-update! c-grid not)))
                   (m3-chip "WCAG AA" c-a11y (lambda (_) (signal-update! c-a11y not)))
                   (m3-chip "Dynamic Color" c-dynamic (lambda (_) (signal-update! c-dynamic not))))))

           ;; Right Column (Controls & Text Field)
           (box (direction column width 330 gap 12)
             ,(m3-card 'outlined
                `(text (font-size 14.0 weight 600 color ,(lambda () (theme-token 'text)))
                       "Component Controls")
                (m3-text-field "Project Name (per-corner 4/4/0/0)" name-buf "Enter project name")
                `(box (direction column gap 4)
                   (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted)))
                         "Tonal Elevation Intensity")
                   ,(m3-slider slider-val 0.0 1.0 218))
                (m3-switch sw-dynamic "Dynamic Tonal Color")
                (m3-switch sw-haptics "Emphasized Decelerate")
                `(box (direction row gap 10 align center padding (2 0 0 0))
                   ,(m3-button "Boost +10%"
                               (lambda (_)
                                 (signal-update! progress (lambda (v) (min 1.0 (+ v 0.1)))))
                               'tonal)
                   ,(m3-button "Reset"
                               (lambda (_) (signal-set! progress 0.45))
                               'outlined))
                `(box (direction row justify end padding (2 0 0 0))
                   ,(m3-fab 19 (lambda (_) (signal-set! snack-msg "M3 tokens saved")) "Save Tokens")))
             (box (flex 1))
             ,(m3-snackbar snack-msg "Undo"
                           (lambda (_) (signal-set! snack-msg "")))))))

       ;; Portal Dialog (28px XL corners, Escape to dismiss)
       ,(m3-dialog dlg-open
                   "Publish Material 3 Spec?"
                   "Sync tonal surface roles, emphasized easing presets, and adaptive tokens."
                   (lambda ()
                     (signal-set! snack-msg "Published M3 spec v1.4"))))))

;; =======================================================================
;; 2. Microsoft Fluent 2 View
;; =======================================================================
(define (build-fluent2-view mode-sig)
  (let ((pivot-idx (make-signal 0))
        (mat-idx (make-signal 0))
        (opacity-val (make-signal 0.78))
        (sw-mica (make-signal #t))
        (sw-sync (make-signal #f))
        (cb-telemetry (make-signal #t))
        (dlg-open (make-signal #f))
        (prog (make-signal 0.64))
        (title-buf (make-text-buffer "Q4 Architecture Review")))
    `(box (direction column flex 1 bg ,(lambda () (theme-token 'bg)))
       ;; Command Bar
       ,(fluent-command-bar "Fluent 2 · Microsoft 365 Studio"
          (fluent-button "New" (lambda (_) (signal-set! prog 0.25)) 'subtle)
          (fluent-button "Sync" (lambda (_) (signal-set! prog 0.85)) 'secondary)
          (fluent-button "Deploy" (lambda (_) (signal-set! dlg-open #t)) 'primary))

       ;; Pivot Tabs Bar
       (box (padding (0 20) bg ,(lambda () (theme-token 'surface-alt))
             border-width 1.0 border-color ,(lambda () (theme-token 'border-subtle)))
         ,(fluent-pivot-tabs '("Overview" "Materials" "Components" "Motion") pivot-idx))

       ;; Main Body
       (box (direction column flex 1 padding 18 gap 14)
         ;; InfoBar
         ,(fluent-info-bar 'info
            "Mica & Acrylic Materials Active"
            "Backdrop blur + directional elevation shadows (shadow-ox/oy) + Fast-Out Decelerate curve.")

         ;; 12-Column Grid with col-span (7 + 5)
         (box (display grid grid-cols 12 gap 14 flex 1)
           ;; Left 7 columns
           (box (col-span 7 direction column gap 14)
             ;; Translucent Acrylic Hero Card
             ,(fluent-acrylic-card
                `(box (direction row align center justify space-between)
                   (text (font-size 16.0 weight 600 color ,(lambda () (theme-token 'text)))
                         "Acrylic Glass Surface")
                   (box (direction row gap 6)
                     ,(fluent-badge "Fluent 2" 'brand)
                     ,(fluent-badge "120Hz" 'success)
                     ,(fluent-badge "Beta" 'warning)))
                `(text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                       "Subtle 4px/8px geometry, 1px specular rim border, and soft depth shadow.")
                `(box (direction row gap 8 align center)
                   ,(fluent-button "Primary Action" (lambda (_) #f) 'primary)
                   ,(fluent-button "Secondary" (lambda (_) #f) 'secondary)
                   ,(fluent-button "Outline" (lambda (_) #f) 'outline)
                   ,(fluent-button "Subtle" (lambda (_) #f) 'subtle))
                `(box (direction column gap 6)
                   (text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                         "Build Pipeline Progress")
                   ,(fluent-progress-bar prog)))

             ;; Elevated Neutral Card with Persona list
             ,(fluent-card
                `(text (font-size 14.0 weight 600 color ,(lambda () (theme-token 'text)))
                       "Workspace Contributors")
                `(box (direction row gap 20 align center)
                   ,(fluent-persona "AK" "Alex Kim" "Principal Designer")
                   ,(fluent-persona "ML" "Maya Lin" "Graphics Engineer")
                   ,(fluent-persona "JR" "Jordan Reed" "Motion Lead"))))

           ;; Right 5 columns
           (box (col-span 5 direction column gap 12)
             ,(fluent-card
                `(text (font-size 14.0 weight 600 color ,(lambda () (theme-token 'text)))
                       "Document Properties")
                (fluent-input "Title (Bottom-accent focus line)" title-buf "Enter title")
                (fluent-dropdown "Backdrop Material"
                                 '("Mica Alt (Desktop)" "Acrylic Thin (Transient)" "Solid Neutral")
                                 mat-idx)
                `(box (direction column gap 4)
                   (text (font-size 11.0 color ,(lambda () (theme-token 'text-muted)))
                         "Acrylic Tint Opacity")
                   ,(fluent-slider opacity-val 0.2 1.0 300))
                (fluent-switch sw-mica "Enable Mica Backdrop")
                (fluent-switch sw-sync "Auto-sync Cloud Tokens")
                `(box (height 1 bg ,(lambda () (theme-token 'border-subtle))))
                (fluent-checkbox cb-telemetry "Hardware-accelerated blur"))

             ,(fluent-info-bar 'success
                "All Accessibility Checks Passed"
                "Contrast ratios meet WCAG 2.1 AA across Dark and Light ramps."))))

       ;; Fluent 2 Dialog (8px corners, directional shadow)
       ,(fluent-dialog dlg-open
                       "Deploy Fluent 2 Build?"
                       "Publish updated Mica and Acrylic theme tokens to Microsoft 365 Studio."
                       (lambda () (signal-set! prog 1.0))))))

;; =======================================================================
;; 3. IBM Carbon Design System v11 View
;; =======================================================================
(define (build-carbon-view mode-sig)
  (let ((nav-idx (make-signal 0))
        (tab-idx (make-signal 0))
        (step-idx (make-signal 2))
        (page-sig (make-signal 1))
        (sel-row (make-signal 1))
        (tog-prod (make-signal #t))
        (tog-audit (make-signal #f))
        (modal-open (make-signal #f))
        (cluster-buf (make-text-buffer "us-east-k8s-prod-01")))
    `(box (direction column flex 1)
       ,(carbon-ui-shell
          "IBM" "Carbon Cloud Console"
          '("Cluster Overview" "Workloads" "Observability" "IAM & Access" "Billing")
          nav-idx
          (list
            (carbon-button "Refresh" (lambda (_) #f) 'ghost 'sm)
            (carbon-button "Deploy" (lambda (_) (signal-set! modal-open #t)) 'primary 'sm))
          `(box (direction column flex 1 gap 10)
             ;; Breadcrumb + Tabs
             (box (direction row align center justify space-between)
               ,(carbon-breadcrumb '("Cloud" "Kubernetes" "us-east-prod"))
               (box (direction row gap 6)
                 ,(carbon-tag "v11.62" 'blue)
                 ,(carbon-tag "2x Grid (16-col)" 'teal)
                 ,(carbon-tag "Productive Motion" 'purple)))

             ,(carbon-tabs '("Infrastructure" "Deployments" "Audit Log" "Policies") tab-idx)

             ;; Carbon Progress Indicator (Multi-step workflow stepper)
             ,(carbon-progress-indicator
                '("Provision" "Configure" "Verify" "Live")
                step-idx)

             ;; 16-column Carbon 2x Grid: 4 + 4 + 4 + 4 KPI Tiles
             (box (display grid grid-cols 16 gap 12)
               ,(carbon-tile 4
                  `(text (font-size 11.0 weight 600 color ,(lambda () (theme-token 'text-muted))) "ACTIVE NODES")
                  `(text (font-size 22.0 weight 300 color ,(lambda () (theme-token 'text))) "128")
                  `(text (font-size 11.0 color ,(lambda () (theme-token 'success))) "+4 healthy"))
               ,(carbon-tile 4
                  `(text (font-size 11.0 weight 600 color ,(lambda () (theme-token 'text-muted))) "P99 LATENCY")
                  `(text (font-size 22.0 weight 300 color ,(lambda () (theme-token 'text))) "4.2 ms")
                  `(text (font-size 11.0 color ,(lambda () (theme-token 'text-muted))) "Target < 10 ms"))
               ,(carbon-tile 4
                  `(text (font-size 11.0 weight 600 color ,(lambda () (theme-token 'text-muted))) "THROUGHPUT")
                  `(text (font-size 22.0 weight 300 color ,(lambda () (theme-token 'text))) "94.8k/s")
                  `(text (font-size 11.0 color ,(lambda () (theme-token 'info))) "120Hz telemetry"))
               ,(carbon-tile 4
                  `(text (font-size 11.0 weight 600 color ,(lambda () (theme-token 'text-muted))) "ALERTS")
                  `(text (font-size 22.0 weight 300 color ,(lambda () (theme-token 'text))) "0")
                  `(text (font-size 11.0 color ,(lambda () (theme-token 'text-muted))) "All SLOs met")))

             ;; 16-column Main Split: 10-col Data Table + Pagination + 6-col Controls/Accordion
             (box (display grid grid-cols 16 gap 12 flex 1)
               (box (col-span 10 direction column gap 10)
                 (box (direction column)
                   ,(carbon-data-table
                      '("Service" "Region" "Replicas" "Status")
                      '(("api-gateway"   "us-east-1" "12/12" "Running")
                        ("wgpu-renderer" "us-west-2" "8/8"   "Running")
                        ("token-sync"    "eu-cent-1" "4/4"   "Healthy")
                        ("audit-stream"  "ap-east-1" "6/6"   "Running"))
                      sel-row)
                   ,(carbon-pagination page-sig 4 42))
                 (box (direction row gap 8)
                   ,(carbon-button "Primary" (lambda (_) #f) 'primary)
                   ,(carbon-button "Secondary" (lambda (_) #f) 'secondary)
                   ,(carbon-button "Tertiary" (lambda (_) #f) 'tertiary)
                   ,(carbon-button "Danger" (lambda (_) #f) 'danger)))

               (box (col-span 6 direction column gap 10)
                 ,(carbon-tile 6
                    (carbon-text-input "Cluster ID" "Immutable identifier" cluster-buf "cluster-id")
                    (carbon-toggle tog-prod "Productive Motion (110ms)")
                    (carbon-toggle tog-audit "Strict Audit Logging"))
                 ,(carbon-accordion
                    '(("2x Grid Architecture" "16-column responsive layout powered by C99 col-span." #t)
                      ("Zero-Shadow Layering" "Elevation expressed via Gray 100/90/80 surface steps." #f)))))))

       ;; Carbon Modal (0px sharp architectural dialog)
       ,(carbon-modal modal-open
                      "Deploy Production Cluster"
                      "Roll out verified workload manifest to us-east-k8s-prod-01 (128 nodes)."
                      (lambda (_) (signal-set! step-idx 3))))))

;; =======================================================================
;; 4. Apple Human Interface Guidelines View
;; =======================================================================
(define (build-apple-view mode-sig)
  (let ((side-idx (make-signal 0))
        (seg-idx (make-signal 0))
        (tog-glass (make-signal #t))
        (tog-spring (make-signal #t))
        (brightness (make-signal 0.74))
        (step-val (make-signal 120))
        (sheet-open (make-signal #f))
        (search-buf (make-text-buffer "")))
    `(box (direction column flex 1 bg ,(lambda () (theme-token 'bg)))
       ;; macOS Window Chrome with Traffic Lights
       ,(hig-window-chrome "System Settings · Apple HIG"
          (hig-search-field search-buf "Search Settings")
          (hig-button "Share" (lambda (_) (signal-set! sheet-open #t)) 'tinted)
          (hig-button "Done" (lambda (_) #f) 'filled))

       ;; NavigationSplitView (Vibrant Sidebar + Detail Pane)
       (box (direction row flex 1)
         ,(hig-sidebar "APPEARANCE"
            (list (list 15 "Display & Glass")
                  (list 10 "Motion & Springs")
                  (list 11 "Workspace")
                  (list 20 "Accessibility")
                  (list 19 "Sync & iCloud"))
            side-idx)

         ;; Detail Pane
         (box (direction column flex 1 padding 18 gap 12)
           ;; Header row + Segmented Control
           (box (direction row align center justify space-between)
             (box (direction column gap 2)
               (text (font-size 20.0 weight 700 color ,(lambda () (theme-token 'text)))
                     "Display & Liquid Glass")
               (text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                     "Continuous Squircle Corners · Spring (response, damping) · Vibrancy"))
             ,(hig-segmented-control '("Auto" "Dark" "Light") seg-idx))

           ;; Inset Grouped Settings List (uses per-corner continuous radii!)
           ,(hig-inset-group "LIQUID GLASS & MOTION"
              (hig-list-row "Liquid Glass Surfaces"
                            "Refractive backdrop blur with specular rim"
                            (hig-toggle tog-glass ""))
              (hig-list-row "Physics Spring Transitions"
                            "Derived from response=0.35s, damping=0.82"
                            (hig-toggle tog-spring ""))
              (hig-list-row "Display Brightness"
                            "HDR luminance curve with pointer-drag knob"
                            (hig-slider brightness 0.0 1.0 180))
              (hig-list-row "Frame Rate Target (Hz)"
                            "ProMotion adaptive 120Hz cadence"
                            (hig-stepper step-val 60 240 30)))

           ;; Continuous Squircle Card + Disclosure Group Row
           (box (direction row gap 14 align start)
             ,(hig-card
                `(box (direction row align center justify space-between)
                   (text (font-size 14.0 weight 600 color ,(lambda () (theme-token 'text)))
                         "Spring Presets")
                   ,(hig-badge "Snappy" #x0A84FFFF))
                `(text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                       "snappy (0.3s, 0.85) · bouncy (0.45s, 0.65) · smooth (0.5s, 1.0)")
                `(box (direction row gap 8)
                   ,(hig-button "Filled" (lambda (_) #f) 'filled)
                   ,(hig-button "Tinted" (lambda (_) #f) 'tinted)
                   ,(hig-button "Gray" (lambda (_) #f) 'gray)
                   ,(hig-button "Plain" (lambda (_) #f) 'plain)))

             (box (flex 1)
               ,(hig-disclosure-group "Advanced Geometry" #t
                  `(text (font-size 12.0 color ,(lambda () (theme-token 'text-muted)))
                         "Superellipse G2 continuity with per-corner radii & Liquid Glass refraction."))))

           (box (flex 1))

           ;; Floating Liquid Glass Toolbar (justify space-evenly + backdrop blur)
           (box (direction row justify center)
             ,(hig-glass-toolbar
                (hig-button "Undo" (lambda (_) #f) 'plain)
                (hig-button "Preview" (lambda (_) #f) 'gray)
                (hig-button "Inspect" (lambda (_) #f) 'tinted)
                (hig-button "Apply" (lambda (_) #f) 'filled)))))

       ;; Apple HIG Modal Sheet (20px continuous squircle + smooth spring)
       ,(hig-sheet sheet-open
                   "Share Display Profile"
                   "Export your Liquid Glass vibrancy and ProMotion spring settings as a system preset."
                   (lambda () #f)))))


;; =======================================================================
;; Extended Full Component Galleries (all 92 new official components)
;; =======================================================================
(define (build-m3-gallery-view mode-sig)
  (let ((ico-tog (make-signal #t))
        (cb-tri (make-signal 'indeterminate))
        (cb-on (make-signal #t))
        (rad (make-signal 'tonal))
        (sel-item (make-signal #t))
        (nav-b (make-signal 'home))
        (nav-d (make-signal 'inbox))
        (bs-open (make-signal #f))
        (ss-open (make-signal #f))
        (srch (make-signal ""))
        (day (make-signal 14))
        (hr (make-signal 9))
        (mn (make-signal 30))
        (car-idx (make-signal 0)))
    `(box (direction row flex 1 bg ,(lambda () (theme-token 'bg)))
       ,(m3-nav-drawer "Material 3"
          (list (list 'inbox "Inbox" 11)
                (list 'files "Design Tokens" 13)
                (list 'tune "Motion & Shape" 10)
                (list 'save "Saved Specs" 19))
          nav-d)
       (box (direction column flex 1 padding 16 gap 10)
         (box (direction row align center justify space-between gap 12)
           (box (direction column gap 2)
             ,(m3-type 'title-large "Material Design 3 · Full Component Gallery")
             ,(m3-type 'body-small "15-step Type Scale · Expressive Split Button · Date/Time Pickers · Carousel · Sheets"
                       (lambda () (theme-token 'text-muted))))
           (box (width 280)
             ,(m3-search-bar srch "Search M3 components...")))

         ;; Row 1: Icon Buttons, Split Button, Badges, Circular Progress, Tooltip, Sheet triggers
         (box (direction row align center flex-wrap #t gap 10)
           ,(m3-icon-button 15 (lambda (_) #f) 'filled ico-tog)
           ,(m3-icon-button 16 (lambda (_) #f) 'tonal)
           ,(m3-icon-button 19 (lambda (_) #f) 'outlined)
           ,(m3-split-button "Publish" (lambda (_) #f)
              (list (list "Save Draft" (lambda (_) #f) 13)
                    (list "Archive" (lambda (_) #f) 11)))
           ,(m3-badge #f)
           ,(m3-badge 42)
           ,(m3-progress-circular 0.72 34)
           ,(m3-tooltip (m3-button "Hover Tip" (lambda (_) #f) 'tonal) "M3 Inverse Tooltip")
           ,(m3-button "Bottom Sheet" (lambda (_) (signal-set! bs-open #t)) 'outlined)
           ,(m3-button "Side Sheet" (lambda (_) (signal-set! ss-open #t)) 'outlined))

         ,(m3-divider 0)

         ;; Row 2: 3-column structured gallery
         (box (direction row gap 12 flex 1 align start)
           ;; Col 1: Selection Controls + Expressive List + Menu
           (box (direction column gap 8 flex 1)
             ,(m3-checkbox "Tri-state Indeterminate" cb-tri)
             ,(m3-checkbox "Dynamic Color Seed" cb-on)
             ,(m3-radio-group '((tonal "Tonal Elevation") (elevated "Shadow Elevation")) rad)
             ,(m3-list
                (m3-list-item "Expressive List Item" "Morphs corner radius on select" 11 (m3-badge 3) (lambda (_) #f) sel-item)
                (m3-list-item "Standard List Item" "4px resting radius" 13 #f (lambda (_) #f)))
             ,(m3-menu (list (list "Duplicate Spec" (lambda (_) #f) 14)
                             (list "Export Tokens" (lambda (_) #f) 19))))

           ;; Col 2: Date Picker (28px XL corners)
           (box (width 260)
             ,(m3-date-picker "December 2026" day 31))

           ;; Col 3: Time Picker + Multi-browse Carousel
           (box (direction column gap 10 width 250)
             ,(m3-time-picker hr mn)
             ,(m3-carousel '(("Hero 3x" "Dynamic") ("Peek" "1x") ("End" "1x")) car-idx)))

         ;; Bottom App Bar + Navigation Bar
         ,(m3-bottom-app-bar
            (list (m3-icon-button 17 (lambda (_) #f))
                  (m3-icon-button 18 (lambda (_) #f))
                  (m3-icon-button 19 (lambda (_) #f)))
            (m3-fab 7 (lambda (_) #f)))
         ,(m3-nav-bar
            (list (list 'home "Home" 11) (list 'files "Specs" 13) (list 'tune "Tokens" 10) (list 'save "Saved" 19))
            nav-b))
       ,(m3-bottom-sheet bs-open "M3 Bottom Sheet"
          (m3-type 'body-medium "28px top corners with drag handle and Escape dismissal."))
       ,(m3-side-sheet ss-open "M3 Side Sheet"
          (m3-type 'body-medium "Right-docked inspector panel with 16px leading corners.")))))

(define (build-fluent2-gallery-view mode-sig)
  (let ((combo (make-signal "Acrylic"))
        (sort-c (make-signal 0))
        (sort-a (make-signal #t))
        (sel-rows (make-signal '(0)))
        (drw-open (make-signal #f))
        (rad (make-signal 'mica))
        (rate (make-signal 4))
        (srch (make-signal ""))
        (spin (make-signal 24))
        (ta (make-signal ""))
        (tree-sel (make-signal 'app)))
    `(box (direction column flex 1 padding 16 gap 12 bg ,(lambda () (theme-token 'bg)))
       ;; Header bar: Title + Breadcrumb on left, Avatar + AvatarGroup + Drawer CTA on right
       (box (direction row align center justify space-between)
         (box (direction column gap 3)
           ,(fluent-text 'title3 "Microsoft Fluent 2 · Full Component Gallery")
           ,(fluent-breadcrumb (list (list "Fluent 2" (lambda (_) #f))
                                     (list "Components" (lambda (_) #f))
                                     "Full Gallery")))
         (box (direction row align center gap 10)
           ,(fluent-avatar "KW" 32 'available)
           ,(fluent-avatar-group '("AB" "CD" "EF") 28)
           ,(fluent-button "Open Drawer" (lambda (_) (signal-set! drw-open #t)) 'primary)))

       ;; Balanced 12-column Fluent 2 Card Grid (6 + 6)
       (box (display grid grid-cols 12 gap 14 flex 1)
         ;; Left 6 Columns: Form Inputs Card + Selection & Status Card
         (box (col-span 6 direction column gap 12)
           ,(fluent-card
              `(box (direction row align center justify space-between)
                 ,(fluent-text 'subtitle2 "Inputs, Combobox & Validation")
                 ,(fluent-badge "Fluent 2" 'brand))
              (fluent-searchbox srch "Search Fluent 2 controls...")
              (fluent-field "Surface Material (Combobox)"
                (fluent-combobox '("Mica" "Acrylic" "Smoke" "Solid") combo "Filter material...")
                "Validated Fluent 2 token" 'success)
              `(box (direction row align center gap 12)
                 (box (flex 1) ,(fluent-spin-button spin 0 100 4))
                 ,(fluent-rating rate 5))
              (fluent-textarea ta "Multi-line Fluent 2 Textarea (no line-number gutter)..." 68))

           ,(fluent-card
              (fluent-text 'subtitle2 "Selection, Tags & Loading States")
              (fluent-radio-group '((mica "Mica Alt Surface") (acrylic "Acrylic Backdrop Blur")) rad)
              (fluent-tag-group
                (fluent-tag "Fluent 2" (lambda (_) #f))
                (fluent-tag "4px / 8px" (lambda (_) #f))
                (fluent-tag "Directional Shadow"))
              (fluent-divider "Status & Loading")
              `(box (direction row align center justify space-between gap 12)
                 ,(fluent-spinner "Syncing tokens" 22)
                 ,(fluent-link "Fluent 2 Spec" (lambda (_) #f))
                 (box (direction row align center gap 8)
                   ,(fluent-skeleton 24 24 12.0)
                   (box (direction column gap 4)
                     ,(fluent-skeleton 76 8 4.0)
                     ,(fluent-skeleton 52 8 4.0))))))

         ;; Right 6 Columns: DataGrid Card + Navigation Card + Overlays & Toast Card
         (box (col-span 6 direction column gap 12)
           ,(fluent-card
              `(box (direction row align center justify space-between)
                 ,(fluent-text 'subtitle2 "Sortable DataGrid")
                 ,(fluent-badge "4 rows" 'tint))
              (fluent-data-grid
                '("Component" "Category" "Status")
                '(("DataGrid" "Data" "Verified")
                  ("Combobox" "Input" "Verified")
                  ("Tree" "Navigation" "Verified")
                  ("Toast" "Feedback" "Verified"))
                sort-c sort-a sel-rows))

           ,(fluent-card
              (fluent-text 'subtitle2 "Navigation Tree & Accordion")
              `(box (direction row gap 12 align start)
                 (box (flex 1)
                   ,(fluent-tree '((root "npl-ui" ((app "fluent2.sld") (ext "fluent2-ext.sld")))) tree-sel))
                 (box (flex 1)
                   ,(fluent-accordion
                      (list (list "Elevation Ramp" (fluent-text 'caption1 "Shadow2..Shadow64 directional depth") #t)
                            (list "Motion Curve" (fluent-text 'caption1 "Fast-Out Decelerate 187ms") #f))))))

           ,(fluent-card
              (fluent-text 'subtitle2 "Feedback, Popover & Menu")
              (fluent-toast "Tokens Verified" "All 25 Fluent 2 extended controls rendered at 120Hz." 'success (lambda (_) #f))
              `(box (direction row align start justify space-between gap 12)
                 (box (direction row align center gap 8)
                   ,(fluent-tooltip (fluent-button "Tooltip" (lambda (_) #f) 'secondary) "Fluent 2 Tooltip")
                   ,(fluent-popover
                      (lambda (tog open) (fluent-button "Popover" (lambda (_) (tog)) 'secondary))
                      (lambda (close) (fluent-text 'caption1 "Elevated Popover Surface"))))
                 ,(fluent-menu (list (list "Inspect Node" (lambda (_) #f) 10)
                                     (list "Copy Token" (lambda (_) #f) 13)))))))

       ,(fluent-drawer drw-open "Fluent 2 Inspector Drawer" 'right
          (fluent-text 'body1 "Right-docked overlay drawer with Escape dismissal.")))))

(define (build-carbon-gallery-view mode-sig)
  (let ((cb (make-signal #t))
        (rad (make-signal 'g90))
        (cs (make-signal 'yaml))
        (dd (make-signal "us-east-1"))
        (ms (make-signal '("GPU" "120Hz")))
        (day (make-signal 14))
        (files (make-signal '("cluster-manifest.yaml" "carbon-g90.json")))
        (il-st (make-signal 'finished))
        (num (make-signal 16))
        (srch (make-signal ""))
        (sl (make-signal 64.0))
        (ta (make-signal ""))
        (tree-sel (make-signal 'svc))
        (tbl-sel (make-signal '(0))))
    `(box (direction column flex 1 padding 16 gap 10 bg ,(lambda () (theme-token 'bg)))
       (box (direction row align center justify space-between)
         (box (direction column gap 2)
           ,(carbon-type 'heading-03 "IBM Carbon v11 · Full Component Gallery (0px Sharp)")
           ,(carbon-type 'label-01 "White / g10 / g90 / g100 Themes · Zero Shadows · IBM Plex Scale · 2x 16-Col Grid"
                         (lambda () (theme-token 'text-muted))))
         (box (direction row align center gap 8)
           ,(carbon-inline-loading il-st "All checks passed")
           ,(carbon-loading 22)
           ,(carbon-overflow-menu (list (list "Restart Cluster" (lambda (_) #f))
                                        (list "Download Logs" (lambda (_) #f))))))

       (box (direction row gap 14 flex 1 align start)
         ;; Col 1: Search, Content Switcher, Code Snippet, Dropdown, MultiSelect, Number, Slider, Progress
         (box (direction column gap 8 flex 1)
           ,(carbon-search srch "Filter IBM Carbon resources...")
           ,(carbon-content-switcher '((yaml "YAML") (json "JSON") (hcl "HCL")) cs)
           ,(carbon-code-snippet "npl --locked test --suite carbon-v11")
           (box (direction row gap 8)
             (box (flex 1) ,(carbon-dropdown "Region" '("us-east-1" "eu-west-1" "ap-east-1") dd))
             (box (flex 1) ,(carbon-multi-select "Flags" '("GPU" "120Hz" "ZeroShadow") ms)))
           ,(carbon-number-input "Worker Replicas" num 1 64 1)
           ,(carbon-slider "Batch Concurrency" sl 0.0 100.0)
           ,(carbon-progress-bar "Cluster Rollout" 0.82)
           (box (direction row align center gap 12)
             ,(carbon-checkbox "Immutable Audit" cb)
             ,(carbon-link "Carbon Spec" (lambda (_) #f))
             ,(carbon-skeleton 56 12)))

         ;; Col 2: Batch Data Table, Structured List, Date Picker, File Uploader, Tree, Radio, TextArea
         (box (direction column gap 8 flex 1)
           ,(carbon-data-table-advanced
              '("Service" "Zone" "State")
              '(("api-gateway" "us-east-1" "Running")
                ("wgpu-worker" "eu-cent-1" "Running"))
              tbl-sel #f)
           (box (direction row gap 8 align start)
             (box (flex 1)
               ,(carbon-structured-list '("Invariant" "Value") '(("Corner Radius" "0px") ("Drop Shadow" "None"))))
             (box (width 225)
               ,(carbon-date-picker "Dec 2026" day 31)))
           (box (direction row gap 8 align start)
             (box (flex 1) ,(carbon-file-uploader files (lambda (_) #f)))
             (box (flex 1) ,(carbon-tree-view '((cluster "prod-k8s" ((svc "gateway") (log "audit")))) tree-sel)))
           (box (direction row align center gap 12)
             ,(carbon-radio-group '((g90 "Gray 90") (g100 "Gray 100")) rad)
             ,(carbon-list '("0px sharp corners" "2x 16-col grid") #t)
             ,(carbon-tooltip (carbon-button "Tip" (lambda (_) #f) 'ghost) "0px Carbon Tooltip")
             ,(carbon-popover (lambda (t o) (carbon-button "Pop" (lambda (_) (t)) 'tertiary))
                              (lambda (c) (carbon-type 'label-01 "Sharp Popover"))))
           ,(carbon-text-area "Audit Annotation" ta "Zero-shadow architectural note..." 44))))))

(define (build-apple-gallery-view mode-sig)
  (let ((al-open (make-signal #f))
        (as-open (make-signal #f))
        (tab (make-signal 'browse))
        (pg (make-signal 1))
        (col (make-signal #x0A84FFFF))
        (day (make-signal 14))
        (pck (make-signal "ProMotion 120Hz"))
        (cb (make-signal #t))
        (rad (make-signal 'glass))
        (tf (make-signal ""))
        (tv (make-signal ""))
        (toks (make-signal '("SwiftUI" "LiquidGlass" "Metal" "120Hz")))
        (out-sel (make-signal 'scene)))
    `(box (direction column flex 1 padding 16 gap 10 bg ,(lambda () (theme-token 'bg)))
       (box (direction row align center justify space-between)
         (box (direction column gap 2)
           ,(hig-type 'title2 "Apple HIG · Full Component Gallery")
           ,(hig-path-control '("Macintosh HD" "Developer" "npl-ui" "apple-hig-ext.sld")))
         (box (direction row align center gap 8)
           ,(hig-button "Alert" (lambda (_) (signal-set! al-open #t)) 'tinted)
           ,(hig-button "Action Sheet" (lambda (_) (signal-set! as-open #t)) 'filled)))

       (box (direction row gap 14 flex 1 align start)
         ;; Col 1: Controls, Token Field, Picker, Color Well, Progress & Gauge, Text View
         (box (direction column gap 10 flex 1)
           ,(hig-box "Controls, Tokens & Pickers"
              (hig-text-field tf "Spotlight filter...")
              (hig-token-field toks)
              `(box (direction row align center justify space-between gap 10)
                 ,(hig-picker '("ProMotion 120Hz" "Standard 60Hz" "Adaptive") pck)
                 ,(hig-color-well col))
              `(box (direction row align center gap 16)
                 ,(hig-checkbox "Continuous Squircle" cb)
                 ,(hig-radio-group '((glass "Liquid Glass") (solid "Opaque")) rad)))
           ,(hig-box "Progress Indicators, Horseshoe Gauge & Page Control"
              (hig-progress-linear 0.78)
              `(box (direction row align center justify space-evenly gap 12)
                 ,(hig-progress-ring 0.68 40)
                 ,(hig-gauge "GPU 82%" 0.82 58)
                 ,(hig-page-control 5 pg)))
           ,(hig-text-view tv "Apple HIG multi-line text view..." 52))

         ;; Col 2: Date Picker, Outline View, Context Menu, Popover
         (box (direction column gap 10 flex 1)
           ,(hig-date-picker "December 2026" day 31)
           (box (direction row gap 10 align start)
             (box (flex 1)
               ,(hig-box "Outline View"
                  (hig-outline-view '((root "Workspace" ((scene "scene.sld") (gpu "quad.wgsl")))) out-sel)))
             (box (direction column gap 8)
               ,(hig-context-menu (list (list "Quick Look" (lambda (_) #f) 9)
                                        (list "Duplicate" (lambda (_) #f) 14)
                                        (list "Save Preset" (lambda (_) #f) 19)))
               ,(hig-popover
                  (lambda (t o) (hig-button "Glass Popover" (lambda (_) (t)) 'gray))
                  (lambda (c) (hig-type 'footnote "Liquid Glass Popover")))))))

       ;; Floating Liquid Glass Capsule Tab Bar
       (box (direction row justify center)
         ,(hig-tab-bar
            (list (list 'browse "Browse" 11)
                  (list 'search "Search" 9)
                  (list 'tune "Display" 10)
                  (list 'save "Library" 19))
            tab))

       ,(hig-alert al-open "Apply Display Profile?"
          "Liquid Glass vibrancy and 120Hz ProMotion springs will take effect immediately."
          (list (list "Cancel" (lambda (_) #f) 'default)
                (list "Apply" (lambda (_) #f) 'primary)))
       ,(hig-action-sheet as-open "Export Options"
          (list (list "Export High-DPI PNG" (lambda (_) #f))
                (list "Reset Defaults" (lambda (_) #f) 'destructive))))))

;; =======================================================================
;; Top Switcher + Root App
;; =======================================================================
(define (make-showcase initial-ds initial-mode initial-page show-switcher?)
  (lambda ()
    (let ((ds-sig (make-signal initial-ds))
          (mode-sig (make-signal initial-mode))
          (page-sig (make-signal initial-page)))
      (create-effect
        (lambda ()
          (apply-ds-theme! (signal-get ds-sig) (signal-get mode-sig))))
      `(box (flex 1 direction column bg ,(lambda () (theme-token 'bg)))
         ,@(if show-switcher?
               (list
                 `(box (direction row align center justify space-between height 38 padding (0 14)
                        bg #x111114FF border-width 1.0 border-color #x2A2A32FF)
                    (box (direction row align center gap 8)
                      (text (font-size 12.0 weight 700 wrap none color #xE4E4E7FF)
                            "NPL UI · Design Systems")
                      ,@(map
                          (lambda (pair)
                            (let ((id (car pair)) (lbl (cdr pair)))
                              (pressable
                                (lambda (_) (signal-set! ds-sig id))
                                (lambda (hovered active focused)
                                  `(box (height 26 padding (0 10) radius 6.0
                                         align center justify center
                                         bg ,(lambda ()
                                               (if (eq? (signal-get ds-sig) id)
                                                   #x3B82F6FF
                                                   (if (signal-get hovered) #x27272AFF #x1C1C20FF))))
                                     (text (font-size 11.0 weight 600 wrap none
                                            color ,(lambda ()
                                                     (if (eq? (signal-get ds-sig) id)
                                                         #xFFFFFFFF #xA1A1AAFF)))
                                           ,lbl))))))
                          '((m3 . "Material 3")
                            (fluent2 . "Fluent 2")
                            (carbon . "IBM Carbon")
                            (apple . "Apple HIG"))))
                    (box (direction row align center gap 8)
                      ,(pressable
                         (lambda (_)
                           (signal-update! page-sig
                             (lambda (p) (if (eq? p 'workspace) 'gallery 'workspace))))
                         (lambda (hovered active focused)
                           `(box (height 26 padding (0 10) radius 6.0
                                  align center justify center
                                  bg ,(lambda () (if (eq? (signal-get page-sig) 'gallery) #x2563EBFF (if (signal-get hovered) #x27272AFF #x1C1C20FF)))
                                  border-width 1.0 border-color #x3F3F46FF)
                              (text (font-size 11.0 weight 600 wrap none color #xFFFFFFFF)
                                    ,(lambda ()
                                       (if (eq? (signal-get page-sig) 'gallery) "Full Gallery" "Workspace"))))))
                    ,(pressable
                       (lambda (_)
                         (signal-update! mode-sig
                           (lambda (m) (if (eq? m 'dark) 'light 'dark))))
                       (lambda (hovered active focused)
                         `(box (height 26 padding (0 10) radius 6.0
                                align center justify center
                                bg ,(lambda () (if (signal-get hovered) #x27272AFF #x1C1C20FF))
                                border-width 1.0 border-color #x3F3F46FF)
                            (text (font-size 11.0 weight 600 wrap none color #xE4E4E7FF)
                                  ,(lambda ()
                                     (if (eq? (signal-get mode-sig) 'dark) "Light Mode" "Dark Mode")))))))))
               '())
         ,(ui-show (lambda () (and (eq? (signal-get ds-sig) 'm3) (eq? (signal-get page-sig) 'workspace)))
                   (lambda () (build-m3-view mode-sig)))
         ,(ui-show (lambda () (and (eq? (signal-get ds-sig) 'm3) (eq? (signal-get page-sig) 'gallery)))
                   (lambda () (build-m3-gallery-view mode-sig)))
         ,(ui-show (lambda () (and (eq? (signal-get ds-sig) 'fluent2) (eq? (signal-get page-sig) 'workspace)))
                   (lambda () (build-fluent2-view mode-sig)))
         ,(ui-show (lambda () (and (eq? (signal-get ds-sig) 'fluent2) (eq? (signal-get page-sig) 'gallery)))
                   (lambda () (build-fluent2-gallery-view mode-sig)))
         ,(ui-show (lambda () (and (eq? (signal-get ds-sig) 'carbon) (eq? (signal-get page-sig) 'workspace)))
                   (lambda () (build-carbon-view mode-sig)))
         ,(ui-show (lambda () (and (eq? (signal-get ds-sig) 'carbon) (eq? (signal-get page-sig) 'gallery)))
                   (lambda () (build-carbon-gallery-view mode-sig)))
         ,(ui-show (lambda () (and (eq? (signal-get ds-sig) 'apple) (eq? (signal-get page-sig) 'workspace)))
                   (lambda () (build-apple-view mode-sig)))
         ,(ui-show (lambda () (and (eq? (signal-get ds-sig) 'apple) (eq? (signal-get page-sig) 'gallery)))
                   (lambda () (build-apple-gallery-view mode-sig)))))))

;; ---- CLI Entrypoint ---------------------------------------------------
(define (parse-args args)
  (let loop ((rest (cdr args)) (ds 'm3) (mode 'dark) (page 'workspace) (png-path #f))
    (cond
      ((null? rest) (values ds mode page png-path))
      ((and (string=? (car rest) "--ds") (pair? (cdr rest)))
       (let ((v (cadr rest)))
         (loop (cddr rest)
               (cond ((string=? v "m3") 'm3)
                     ((string=? v "fluent2") 'fluent2)
                     ((string=? v "carbon") 'carbon)
                     ((string=? v "apple") 'apple)
                     (else 'm3))
               mode page png-path)))
      ((and (string=? (car rest) "--page") (pair? (cdr rest)))
       (loop (cddr rest) ds mode
             (if (string=? (cadr rest) "gallery") 'gallery 'workspace)
             png-path))
      ((string=? (car rest) "--light")
       (loop (cddr rest) ds 'light page png-path))
      ((and (string=? (car rest) "--headless-png") (pair? (cdr rest)))
       (loop (cddr rest) ds mode page (cadr rest)))
      (else
       (loop (cdr rest) ds mode page png-path)))))

(let-values (((ds mode page png-path) (parse-args (command-line))))
  (if png-path
      (let* ((w 1220)
             (h 820)
             (rgba (ui-run-headless-frame w h (make-showcase ds mode page #t) 1.0)))
        (write-headless-png png-path w h rgba)
        (display "Wrote ") (display ds) (display " (") (display page) (display ") headless PNG to ")
        (display png-path) (newline))
      (ui-run "NPL UI — 4 Design Systems Showcase" 1240 820
              (make-showcase ds mode page #t))))
