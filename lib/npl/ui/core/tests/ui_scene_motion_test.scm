; C-owned oscillator channels keep running during native live resize.
(import (scheme base)
        (npl test)
        (scheme write)
        (npl ui scene)
        (npl ui native))

(test-begin "ui-scene-motion-test")


(test-assert "oscillator APIs resolve"
       (and (procedure? node-oscillate!)
            (procedure? node-oscillate-stop!)
            (procedure? ui-scene-oscillate)
            (procedure? ui-scene-oscillate-stop)))

(define n (make-scene-node 'box))
(ui-scene-oscillate (node-id n) 0 0.0 10.0 1.0 0.0)
(test-assert "oscillator counts as an active animation"
       (= (ui-scene-active-anims) 1))
(ui-scene-tick 0.016)
(test-assert "oscillator stays active across ticks"
       (= (ui-scene-active-anims) 1))
(ui-scene-oscillate-stop (node-id n) 0)
(test-assert "stopping the oscillator clears the count"
       (= (ui-scene-active-anims) 0))

(ui-scene-oscillate (node-id n) 1 5.0 2.0 0.5 0.0)
(ui-scene-node-destroy (node-id n))
(test-assert "destroying a node clears its oscillator"
       (= (ui-scene-active-anims) 0))

(test-end "ui-scene-motion-test")
(finish-tests "ui-scene-motion-test")
