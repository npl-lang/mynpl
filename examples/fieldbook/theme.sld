(define-library (fieldbook theme)
  (export fieldbook-light fieldbook-dark fieldbook-contrast-pairs role)
  (import (scheme base) (npl ui theme))
  (begin
    (define fieldbook-light
      (extend-theme light-theme
        'bg #xFBFAF5FF 'surface #xFBFAF5FF 'surface-alt #xF0F1E8FF
        'surface-hover #xE7EBE0FF 'surface-active #xDCE8DFFF
        'selection #xDCE8DFFF 'border #xCBD3C8FF
        'focus-ring #x245C50FF 'accent #x245C50FF
        'text #x232824FF 'text-muted #x505D55FF 'warning #x8A411CFF))
    (define fieldbook-dark
      (extend-theme dark-theme
        'bg #x202720FF 'surface #x202720FF 'surface-alt #x181D19FF
        'surface-hover #x2C382FFF 'surface-active #x34493DFF
        'selection #x34493DFF 'border #x405146FF
        'focus-ring #x91CEB7FF 'accent #x91CEB7FF
        'text #xE8EDE6FF 'text-muted #xB4C0B5FF 'warning #xFCC096FF))
    (define (role token) (lambda () (theme-token token)))
    (define fieldbook-contrast-pairs
      '((text surface 4.5) (text surface-alt 4.5) (text surface-hover 4.5)
        (text selection 4.5) (text-muted surface 4.5) (text-muted surface-alt 4.5)
        (accent surface 4.5) (accent surface-alt 4.5) (accent surface-hover 4.5)
        (warning surface 4.5) (focus-ring surface 3.0) (focus-ring surface-alt 3.0)
        (focus-ring selection 3.0)))))
