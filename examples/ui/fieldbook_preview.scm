;; A reference theme, not a Markdown renderer or persisted workspace.
(import (scheme base) (scheme cxr) (scheme file) (scheme process-context) (scheme write)
        (npl ui) (npl ui automation) (only (npl ui scene) scene-root-focused))

(define fieldbook-light
  (extend-theme light-theme
    'bg #xFCFCF7FF 'surface #xFCFCF7FF 'surface-alt #xF3F4ECFF
    'surface-hover #xE8ECE1FF 'surface-active #xDCE8DFFF
    'border #xCBD3C8FF 'border-focus #x245C50FF 'focus-ring #x245C50FF
    'accent #x245C50FF 'accent-hover #x1D5146FF 'accent-text #xFFFFFFFF
    'text #x232824FF 'text-muted #x505D55FF 'selection #xDCE8DFFF))
(define fieldbook-dark
  (extend-theme dark-theme
    'bg #x202720FF 'surface #x202720FF 'surface-alt #x181D19FF
    'surface-hover #x2C382FFF 'surface-active #x34493DFF
    'border #x38483CFF 'border-focus #x91CEB7FF 'focus-ring #x91CEB7FF
    'accent #x91CEB7FF 'accent-hover #xAADEC9FF 'accent-text #x121B16FF
    'text #xE8EDE6FF 'text-muted #xB4C0B5FF 'selection #x34493DFF))

(define (token role)
  (lambda () (theme-token role)))

(define (label size weight role value)
  `(text (font-size ,size weight ,weight color ,(token role)) ,value))

(define (note-row page name activate)
  (pressable activate
    (lambda (hovered active focused)
      `(box (height 32 direction row align center gap 10 padding (0 8) radius 6
             border-width 2 border-color ,(lambda ()
               (if (signal-get focused) (theme-token 'focus-ring) 0))
             bg ,(lambda ()
               (cond ((or (signal-get active) (string=? name (signal-get page)))
                      (theme-token 'selection))
                     ((signal-get hovered) (theme-token 'surface-hover))
                     (else 0))))
         (box (width 3 height 15 radius 1 bg ,(lambda ()
                (if (string=? name (signal-get page)) (theme-token 'accent) 0))))
         ,(label 14 600 'text name)))))

(define (make-fieldbook initial-dark?)
  (lambda ()
    (let ((dark? (make-signal initial-dark?))
          (page (make-signal "Field notes")))
      (define (choose name) (lambda (_) (signal-set! page name)))
      (define (switch-theme _)
        (let ((next (not (signal-peek dark?))))
          (signal-set! dark? next)
          (set-theme! (if next fieldbook-dark fieldbook-light))))
      `(box (flex 1 direction column bg ,(token 'bg))
         (box (height 56 direction row align center gap 12 padding (0 22)
               bg ,(token 'surface-alt))
           ,(label 18 700 'text "Fieldbook")
           ,(label 12 600 'text-muted "REFERENCE WORKSPACE")
           (box (flex 1))
           ,(ui-button (lambda () (if (signal-get dark?) "Light theme" "Dark theme"))
                       switch-theme 'ghost 'sm))
         (box (flex 1 direction row)
           (box (width 200 shrink 0 direction column gap 10 padding 18
                 bg ,(token 'surface-alt))
             ,(label 12 700 'text-muted "NOTEBOOK")
             ,(note-row page "Field notes" (choose "Field notes"))
             ,(note-row page "Reading list" (choose "Reading list")))
           (box (flex 1 direction column gap 18 padding (30 40)
                 bg ,(token 'surface))
             ,(label 12 700 'accent "RESEARCH / WORKING NOTES")
             ,(label 36 700 'text (lambda () (signal-get page)))
             ,(label 16 400 'text-muted "中文笔记 · A quiet workspace for linked ideas")
             (box (direction column gap 10 padding 16 radius 6
                   bg ,(token 'surface-hover))
               ,(label 13 700 'accent "CURRENT THREAD")
               ,(label 16 400 'text (lambda ()
                  (if (string=? (signal-get page) "Field notes")
                      "Compare source and preview without rewriting the note."
                      "Read the source before changing how a span is edited."))))
             ,(label 20 700 'text "Next actions")
             ,(label 15 400 'text "1. Check mixed-language source ranges.")
             ,(label 15 400 'text "2. Verify keyboard focus and reading contrast.")
             ,(label 13 400 'text-muted "Static preview · No files are modified.")))
         (box (height 36 direction row align center padding (0 22)
               bg ,(token 'surface-alt))
           ,(label 12 400 'text-muted "Tab to navigate · Enter or Space to activate"))))))

(define (check-theme theme)
  (for-each
    (lambda (pair)
      (let ((fg (assq (car pair) theme))
            (bg (assq (cadr pair) theme)))
        (unless (and fg bg (>= (theme-contrast (cdr fg) (cdr bg)) (caddr pair)))
          (error "Fieldbook contrast check failed" pair))))
    '((text surface 4.5) (text-muted surface 4.5) (text-muted surface-alt 4.5)
      (accent surface 4.5) (accent surface-hover 4.5) (accent-text accent 4.5)
      (accent-text accent-hover 4.5) (focus-ring surface-alt 3.0)
      (focus-ring surface-hover 3.0) (focus-ring selection 3.0)
      (accent selection 3.0) (text selection 4.5))))

(define (check-interaction w h)
  (set-theme! fieldbook-light)
  (let ((auto (ui-auto-mount ((make-fieldbook #f)) w h)))
    (define (focus-is label)
      (let ((node (scene-root-focused (ui-auto-root auto))))
        (unless (and node (string=? (ui-auto-text-content node) label))
          (error "unexpected Fieldbook focus target" label))))
    (ui-auto-tab! auto)
    (focus-is "Dark theme")
    (ui-auto-key! auto 13)
    (focus-is "Light theme")
    (unless (= (theme-token 'bg) (cdr (assq 'bg fieldbook-dark)))
      (error "keyboard theme toggle failed"))
    (ui-auto-tab! auto)
    (focus-is "Field notes")
    (ui-auto-tab! auto)
    (focus-is "Reading list")
    (ui-auto-key! auto 32)
    (unless (ui-auto-find-text-contains auto "Read the source before changing")
      (error "keyboard note switch failed"))))

(define (write-ppm path w h rgba)
  (unless (= (bytevector-length rgba) (* w h 4))
    (error "unexpected headless frame size"))
  (let ((rgb (make-bytevector (* w h 3))))
    (let loop ((i 0) (j 0))
      (when (< j (bytevector-length rgb))
        (bytevector-copy! rgb j rgba i (+ i 3))
        (loop (+ i 4) (+ j 3))))
    (call-with-port (open-binary-output-file path)
      (lambda (port)
        (write-bytevector
          (string->utf8 (string-append "P6\n" (number->string w) " "
                                       (number->string h) "\n255\n"))
          port)
        (write-bytevector rgb port)))))

(let ((args (cdr (command-line))) (w 920) (h 500))
  (cond
    ((null? args)
     (set-theme! fieldbook-light)
     (ui-run "Fieldbook · Workspace reference" w h (make-fieldbook #f)))
    ((equal? args '("--check"))
     (for-each check-theme (list fieldbook-light fieldbook-dark))
     (check-interaction w h)
     (display "Fieldbook contrast and keyboard checks passed\n"))
    ((and (= (length args) 3) (string=? (car args) "--headless")
          (member (cadr args) '("light" "dark")))
     (let ((dark? (string=? (cadr args) "dark")))
       (set-theme! (if dark? fieldbook-dark fieldbook-light))
       (write-ppm (caddr args) w h
         (ui-run-headless-frame w h (make-fieldbook dark?)))))
    (else (error "usage: fieldbook_preview [--check | --headless light|dark PATH]"))))
