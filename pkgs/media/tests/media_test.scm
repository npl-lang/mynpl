(import (scheme base)
        (npl test)
        (npl ui media))

(test-begin "npl-ui-media")

(test-group "media availability and guards"
  (test-assert "ui-media-available? returns boolean"
               (boolean? (ui-media-available?)))
  (test-assert "ui-media-decode-image rejects invalid data safely"
               (<= (ui-media-decode-image (bytevector 0 1 2 3) 32 32) 0)))

(test-end "npl-ui-media")
(finish-tests "npl-ui-media")
