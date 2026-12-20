(define-library (npl ui media)
  (export ui-media-available?
          ui-audio-open ui-audio-play ui-audio-pause ui-audio-seek
          ui-audio-set-volume ui-audio-set-eq ui-audio-close ui-audio-status
          ui-media-decode-image)
  (import (npl ui native)))
