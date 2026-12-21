; Native cursor protocol: symbol mapping, headless rejection, invalid tokens.
(import (scheme base)
        (npl test)
        (scheme write)
        (npl ui native))

(test-begin "ui-cursor-test")


(test-assert "cursor symbols are accepted"
       (guard (e (else #f))
         (and (= (ui-window-set-cursor 1 'default) -1)
              (= (ui-window-set-cursor 1 'pointer) -1)
              (= (ui-window-set-cursor 1 'text) -1)
              (= (ui-window-set-cursor 1 'ew-resize) -1)
              (= (ui-window-set-cursor 1 'ns-resize) -1)
              (= (ui-window-set-cursor 1 'crosshair) -1))))

(test-assert "unknown cursor symbol raises"
       (guard (e (else #t))
         (ui-window-set-cursor 1 'sparkles)
         #f))

(test-assert "headless window has no native cursor"
       (= (ui-window-set-cursor 0 'pointer) -1))

(test-end "ui-cursor-test")
(finish-tests "ui-cursor-test")
