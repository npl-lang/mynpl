; Glass/material convenience surfaces + tw glass tokens.
(import (scheme base)
        (npl test)
        (scheme write)
        (npl ui)
        (npl ui components)
        (npl ui sxml))

(test-begin "ui-surfaces-test")


(define glass-props (tw 'glass))
(test-assert "tw glass enables glass"
       (and (memq 'glass glass-props) (eq? (cadr (memq 'glass glass-props)) #t)))
(test-assert "tw glass sets strength"
       (= (cadr (memq 'glass-strength glass-props)) 1.0))
(test-assert "tw glass-strong is stronger"
       (> (cadr (memq 'glass-strength (tw 'glass-strong))) 1.0))

(define gp (glass-panel `(text (font-size 12.0 color #xFFFFFFFF) "glass")))
(define gp-props (vnode-props gp))
(test-assert "glass-panel emits glass #t"
       (eq? (cdr (assq 'glass gp-props)) #t))
(test-assert "glass-panel has rim"
       (= (cdr (assq 'glass-edge gp-props)) 26.0))

(define sp (surface-panel `(text (font-size 12.0 color #xFFFFFFFF) "panel")))
(define sp-props (vnode-props sp))
(test-assert "surface-panel is theme-aware (glass is a thunk)"
       (procedure? (cdr (assq 'glass sp-props))))
(test-assert "surface-panel provides a surface bg"
       (procedure? (cdr (assq 'bg sp-props))))

(test-end "ui-surfaces-test")
(finish-tests "ui-surfaces-test")
