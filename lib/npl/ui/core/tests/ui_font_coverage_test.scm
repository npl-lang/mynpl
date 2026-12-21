; Font coverage: shipped UI strings must not fall back to tofu across the
; Latin / CJK / symbol subsets used by the examples.
(import (scheme base)
        (npl test)
        (scheme write)
        (npl ui native))

(test-begin "ui-font-coverage-test")


(define (missing text family)
  (ui-text-missing-glyphs (string->utf8 text) family))

(test-assert "latin sans" (= (missing "NPL Studio 120Hz" 0) 0))
(test-assert "latin mono" (= (missing "(define (compose f g))" 1) 0))
(test-assert "CJK sans" (= (missing "你好世界" 0) 0))
(test-assert "CJK mono" (= (missing "你好" 1) 0))
(test-assert "UI symbols" (= (missing "· — … ✓" 0) 0))
(test-assert "missing glyph is detected"
       (> (missing "𝔘𝔫𝔦𝔠𝔬𝔡𝔢" 0) 0))

(test-end "ui-font-coverage-test")
(finish-tests "ui-font-coverage-test")
