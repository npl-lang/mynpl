; (npl ui music nune-auth) — NetEase Cloud Music Login Modal (QR, SMS, Password)
; & Session Persistence for Nune.
(define-library (npl ui music nune-auth)
  (export make-nune-auth nune-auth?
          nune-auth-open-sig nune-auth-user-sig
          nune-auth-load-session! nune-auth-logout!
          build-nune-account-btn build-nune-login-modal)
  (import (scheme base)
          (scheme file)
          (scheme read)
          (scheme write)
          (scheme process-context)
          (npl fs)
          (npl ui)
          (npl ui native)
          (npl ui signal)
          (npl ui async)
          (npl ui canvas)
          (npl ui primitives)
          (npl ui components)
          (npl ui text-edit)
          (npl ui ds zune)
          (npl ui music netease)
          (npl ui music qrcode)
          (npl thread virtual))
  (begin
    (define-record-type <nune-auth>
      (%make-nune-auth open-sig tab-sig user-sig status-sig
                       qr-matrix-sig qr-status-sig qr-seq
                       session-epoch attempt-seq
                       phone-buf code-buf acct-buf pass-buf
                       sms-cooldown-sig busy-sig)
      nune-auth?
      (open-sig nune-auth-open-sig)
      (tab-sig nune-auth-tab-sig)
      (user-sig nune-auth-user-sig)
      (status-sig nune-auth-status-sig)
      (qr-matrix-sig nune-auth-qr-matrix-sig)
      (qr-status-sig nune-auth-qr-status-sig)
      (qr-seq nune-auth-qr-seq nune-auth-qr-seq-set!)
      (session-epoch nune-auth-session-epoch nune-auth-session-epoch-set!)
      (attempt-seq nune-auth-attempt-seq nune-auth-attempt-seq-set!)
      (phone-buf nune-auth-phone-buf)
      (code-buf nune-auth-code-buf)
      (acct-buf nune-auth-acct-buf)
      (pass-buf nune-auth-pass-buf)
      (sms-cooldown-sig nune-auth-sms-cooldown-sig)
      (busy-sig nune-auth-busy-sig))

    (define (make-nune-auth)
      (%make-nune-auth
        (make-signal #f)
        (make-signal 'qr)
        (make-signal #f)            ; #f or (list uid nickname vip-type)
        (make-signal "")
        (make-signal #f)            ; #f or (cons size bv) from qr-encode
        (make-signal "点击下方生成二维码")
        0
        0
        0
        (make-text-buffer "")
        (make-text-buffer "")
        (make-text-buffer "")
        (make-text-buffer "")
        (make-signal 0)
        (make-signal #f)))

    ;; ---- Session Persistence (~/.npl/nune-session.meta) ---------------
    (define (session-file-path)
      (let ((npl-home (get-environment-variable "NPL_HOME"))
            (home (get-environment-variable "HOME"))
            (win-home (get-environment-variable "USERPROFILE")))
        (cond
          ((and npl-home (> (string-length npl-home) 0))
           (string-append npl-home "/nune-session.meta"))
          ((and home (> (string-length home) 0))
           (string-append home "/.npl/nune-session.meta"))
          ((and win-home (> (string-length win-home) 0))
           (string-append win-home "/.npl/nune-session.meta"))
          (else "nune-session.meta"))))

    (define (save-session! cookie uid nick vip)
      (guard (exn (else #f))
        (let ((path (session-file-path)))
          (call-with-output-file path
            (lambda (port)
              (write (list 'nune-session cookie uid nick vip) port)
              (newline port))))))

    (define (delete-session!)
      (guard (exn (else #f))
        (let ((path (session-file-path)))
          (if (file-exists? path) (delete-file path))
          (not (file-exists? path)))))

    (define (apply-login! auth cookie uid nick vip)
      (nune-auth-session-epoch-set! auth (+ (nune-auth-session-epoch auth) 1))
      (ncm-set-cookie! cookie)
      (let ((saved? (save-session! cookie uid nick vip)))
        (signal-set! (nune-auth-user-sig auth) (list uid nick vip))
        (if saved?
            (begin
              (signal-set! (nune-auth-status-sig auth) "")
              (signal-set! (nune-auth-open-sig auth) #f))
            (signal-set! (nune-auth-status-sig auth)
                         "已登录，但会话文件保存失败（重启后需重新登录）"))))

    (define (nune-auth-load-session! auth live?)
      (guard (exn (else #f))
        (let ((path (session-file-path)))
          (if (file-exists? path)
              (let ((datum (call-with-input-file path read)))
                (if (and (pair? datum) (eq? (car datum) 'nune-session)
                         (= (length datum) 5))
                    (let ((cookie (list-ref datum 1))
                          (uid    (list-ref datum 2))
                          (nick   (list-ref datum 3))
                          (vip    (list-ref datum 4)))
                      (nune-auth-session-epoch-set! auth (+ (nune-auth-session-epoch auth) 1))
                      (let ((my-epoch (nune-auth-session-epoch auth)))
                        (ncm-set-cookie! cookie)
                        (signal-set! (nune-auth-user-sig auth) (list uid nick vip))
                        (if live?
                            (ui-spawn-async
                              (lambda ()
                                (let ((fresh (ncm-account-status cookie)))
                                  (ui-enqueue-main!
                                    (lambda ()
                                      (if (= my-epoch (nune-auth-session-epoch auth))
                                          (cond
                                            ((pair? fresh)
                                             (signal-set! (nune-auth-user-sig auth) fresh)
                                             (save-session! cookie
                                                            (list-ref fresh 0)
                                                            (list-ref fresh 1)
                                                            (list-ref fresh 2)))
                                            ((not fresh)
                                             ;; Confirmed rejected session -> clear stored credentials
                                             (ncm-clear-cookie!)
                                             (delete-session!)
                                             (signal-set! (nune-auth-user-sig auth) #f)
                                             (signal-set! (nune-auth-status-sig auth) "登录已失效，请重新登录"))
                                            ;; 'network-error -> keep restored local session
                                            (else #f)))))))
                              #f))))))))))

    (define (nune-auth-logout! auth)
      (nune-auth-session-epoch-set! auth (+ (nune-auth-session-epoch auth) 1))
      (nune-auth-qr-seq-set! auth (+ (nune-auth-qr-seq auth) 1))
      (nune-auth-attempt-seq-set! auth (+ (nune-auth-attempt-seq auth) 1))
      (ncm-clear-cookie!)
      (let ((removed? (delete-session!)))
        (signal-set! (nune-auth-user-sig auth) #f)
        (signal-set! (nune-auth-status-sig auth)
          (if removed?
              "已退出登录"
              "已退出当前会话，但本地凭证文件删除失败，请检查文件权限后重试"))))

    ;; ---- QR Code Login Flow -------------------------------------------
    (define (start-qr-login! auth)
      (nune-auth-qr-seq-set! auth (+ (nune-auth-qr-seq auth) 1))
      (let ((my-seq (nune-auth-qr-seq auth)))
        (signal-set! (nune-auth-qr-matrix-sig auth) #f)
        (signal-set! (nune-auth-qr-status-sig auth) "正在获取网易云二维码...")
        (ui-spawn-async
          (lambda ()
            (let ((key (ncm-qr-unikey)))
              (if (not key)
                  (ui-enqueue-main!
                    (lambda ()
                      (if (= my-seq (nune-auth-qr-seq auth))
                          (signal-set! (nune-auth-qr-status-sig auth) "获取二维码失败，请重试"))))
                  (let* ((url (ncm-qr-url key))
                         (qr  (qr-encode url)))
                    (ui-enqueue-main!
                      (lambda ()
                        (if (= my-seq (nune-auth-qr-seq auth))
                            (begin
                              (signal-set! (nune-auth-qr-matrix-sig auth) qr)
                              (signal-set! (nune-auth-qr-status-sig auth)
                                           "请使用网易云音乐 App 扫码登录")))))
                    ;; Poll QR status every 2s until expired/success/closed
                    (let poll ()
                      (virtual-thread-sleep! 2.0)
                      (if (and (= my-seq (nune-auth-qr-seq auth))
                               (untrack (lambda () (signal-get (nune-auth-open-sig auth)))))
                          (let* ((res (ncm-qr-check key))
                                 (code (list-ref res 0))
                                 (nick (list-ref res 2))
                                 (ck   (list-ref res 3)))
                            (cond
                              ((= code 803)
                               (if (and (string? ck) (> (string-length ck) 8))
                                   (let* ((acct (ncm-account-status ck))
                                          (ok-acct (and (pair? acct) acct))
                                          (uid  (if ok-acct (list-ref ok-acct 0) 0))
                                          (unm  (if ok-acct (list-ref ok-acct 1)
                                                    (if (> (string-length nick) 0) nick "网易云用户")))
                                          (vip  (if ok-acct (list-ref ok-acct 2) 0)))
                                     (ui-enqueue-main!
                                       (lambda ()
                                         (if (and (= my-seq (nune-auth-qr-seq auth))
                                                  (untrack (lambda () (signal-get (nune-auth-open-sig auth)))))
                                             (apply-login! auth ck uid unm vip)))))
                                   (ui-enqueue-main!
                                     (lambda ()
                                       (if (= my-seq (nune-auth-qr-seq auth))
                                           (signal-set! (nune-auth-qr-status-sig auth)
                                                        "未获取到有效登录凭证，请刷新二维码重试"))))))
                              ((= code 802)
                               (ui-enqueue-main!
                                 (lambda ()
                                   (if (= my-seq (nune-auth-qr-seq auth))
                                       (signal-set! (nune-auth-qr-status-sig auth)
                                         (string-append "已扫码 (" nick ")，请在手机上确认")))))
                               (poll))
                              ((= code 800)
                               (ui-enqueue-main!
                                 (lambda ()
                                   (if (= my-seq (nune-auth-qr-seq auth))
                                       (signal-set! (nune-auth-qr-status-sig auth)
                                                    "二维码已过期，点击刷新")))))
                              (else (poll))))))))))
          #f)))

    ;; ---- SMS Captcha & Password Login Actions -------------------------
    (define (send-sms-code! auth)
      (let ((phone (untrack (lambda () (text-buffer-text (nune-auth-phone-buf auth)))))
            (cd (untrack (lambda () (signal-get (nune-auth-sms-cooldown-sig auth))))))
        (cond
          ((> cd 0) #f)
          ((< (string-length phone) 6)
           (signal-set! (nune-auth-status-sig auth) "请输入有效的手机号"))
          (else
           (signal-set! (nune-auth-sms-cooldown-sig auth) 1)
           (signal-set! (nune-auth-status-sig auth) "正在发送验证码...")
           (ui-spawn-async
             (lambda ()
               (let ((res (ncm-sms-send phone)))
                 (ui-enqueue-main!
                   (lambda ()
                     (signal-set! (nune-auth-status-sig auth) (cadr res))
                     (if (car res)
                         (begin
                           (signal-set! (nune-auth-sms-cooldown-sig auth) 60)
                           (ui-spawn-async
                             (lambda ()
                               (let loop ((sec 60))
                                 (if (> sec 0)
                                     (begin
                                       (virtual-thread-sleep! 1.0)
                                       (ui-enqueue-main!
                                         (lambda ()
                                           (signal-set! (nune-auth-sms-cooldown-sig auth) (- sec 1))))
                                       (loop (- sec 1))))))
                             #f))
                         (signal-set! (nune-auth-sms-cooldown-sig auth) 0))))))
             #f)))))

    (define (submit-captcha-login! auth)
      (let ((phone (untrack (lambda () (text-buffer-text (nune-auth-phone-buf auth)))))
            (code  (untrack (lambda () (text-buffer-text (nune-auth-code-buf auth))))))
        (if (or (< (string-length phone) 6) (< (string-length code) 4))
            (signal-set! (nune-auth-status-sig auth) "请输入手机号与验证码")
            (begin
              (nune-auth-attempt-seq-set! auth (+ (nune-auth-attempt-seq auth) 1))
              (let ((my-att (nune-auth-attempt-seq auth)))
                (signal-set! (nune-auth-busy-sig auth) #t)
                (signal-set! (nune-auth-status-sig auth) "正在验证登录...")
                (ui-spawn-async
                  (lambda ()
                    (let ((res (ncm-login-captcha phone code)))
                      (ui-enqueue-main!
                        (lambda ()
                          (if (and (= my-att (nune-auth-attempt-seq auth))
                                   (untrack (lambda () (signal-get (nune-auth-open-sig auth)))))
                              (begin
                                (signal-set! (nune-auth-busy-sig auth) #f)
                                (if (list-ref res 0)
                                    (apply-login! auth (list-ref res 2) (list-ref res 5)
                                                  (list-ref res 3) (list-ref res 4))
                                    (signal-set! (nune-auth-status-sig auth) (list-ref res 1)))))))))
                  #f))))))

    (define (submit-password-login! auth)
      (let ((acct (untrack (lambda () (text-buffer-text (nune-auth-acct-buf auth)))))
            (pass (untrack (lambda () (text-buffer-text (nune-auth-pass-buf auth))))))
        (if (or (= (string-length acct) 0) (= (string-length pass) 0))
            (signal-set! (nune-auth-status-sig auth) "请输入手机号/邮箱和密码")
            (begin
              (nune-auth-attempt-seq-set! auth (+ (nune-auth-attempt-seq auth) 1))
              (let ((my-att (nune-auth-attempt-seq auth)))
                (signal-set! (nune-auth-busy-sig auth) #t)
                (signal-set! (nune-auth-status-sig auth) "正在登录...")
                (ui-spawn-async
                  (lambda ()
                    (let ((res (ncm-login-password acct pass)))
                      (ui-enqueue-main!
                        (lambda ()
                          (if (and (= my-att (nune-auth-attempt-seq auth))
                                   (untrack (lambda () (signal-get (nune-auth-open-sig auth)))))
                              (begin
                                (signal-set! (nune-auth-busy-sig auth) #f)
                                (if (list-ref res 0)
                                    (apply-login! auth (list-ref res 2) (list-ref res 5)
                                                  (list-ref res 3) (list-ref res 4))
                                    (signal-set! (nune-auth-status-sig auth) (list-ref res 1)))))))))
                  #f))))))

    ;; ---- Header Account Button ----------------------------------------
    (define (build-nune-account-btn dark-sig auth)
      (let ((user-sig (nune-auth-user-sig auth)))
        (pressable
          (lambda (_)
            (signal-set! (nune-auth-open-sig auth) #t)
            (if (and (not (untrack (lambda () (signal-get user-sig))))
                     (eq? (untrack (lambda () (signal-get (nune-auth-tab-sig auth)))) 'qr))
                (start-qr-login! auth)))
          (lambda (h _a _f)
            `(box (height 28 padding (0 12) direction row align center gap 6
                   bg ,(lambda () (if (signal-get h)
                                      (zune-color dark-sig 'hover)
                                      (zune-color dark-sig 'surface)))
                   border-width 1.0 border-color ,(lambda () (zune-color dark-sig 'border))
                   while-hover ((scale 1.03))
                   while-tap ((scale 0.96))
                   transition (,zune-spring-snappy))
               (text (font-size 11.0 weight 700 wrap none
                      color ,(lambda () (if (signal-get user-sig) ZUNE-ORANGE (zune-color dark-sig 'text))))
                     ,(lambda ()
                        (let ((u (signal-get user-sig)))
                          (if u (list-ref u 1) "登录 / LOGIN"))))
               ,(ui-show (make-computed (lambda ()
                                          (let ((u (signal-get user-sig)))
                                            (and u (> (list-ref u 2) 0)))))
                  (lambda ()
                    `(box (height 16 padding (0 5) align center justify center bg #xD4A017FF)
                       (text (font-size 9.0 weight 800 wrap none color #x111111FF) "VIP")))))))))

    ;; ---- Login Modal (Portal Overlay) ---------------------------------
    (define (auth-tab-btn dark-sig auth id label)
      (let ((tab-sig (nune-auth-tab-sig auth)))
        (pressable
          (lambda (_)
            (signal-set! tab-sig id)
            (signal-set! (nune-auth-status-sig auth) "")
            (if (eq? id 'qr) (start-qr-login! auth)))
          (lambda (_h _a _f)
            `(box (direction column gap 4 padding (4 0))
               (text (font-size 12.0 weight 700 wrap none
                      color ,(lambda () (if (eq? (signal-get tab-sig) id)
                                            ZUNE-MAGENTA
                                            (zune-color dark-sig 'muted))))
                     ,label)
               (box (height 2 bg ,(lambda () (if (eq? (signal-get tab-sig) id) ZUNE-MAGENTA 0)))))))))

    (define (qr-canvas-view auth)
      (let ((qr-sig (nune-auth-qr-matrix-sig auth)))
        (canvas 196 196
          (lambda (p w h)
            (let ((qr (signal-get qr-sig)))
              (painter-quad! p 0.0 0.0 w h #xFFFFFFFF 0.0)
              (if qr
                  (let* ((sz (qr-size qr))
                         (quiet 4)
                         (cell (/ w (inexact (+ sz (* quiet 2))))))
                    (let rloop ((r 0))
                      (if (< r sz)
                          (begin
                            (let cloop ((c 0))
                              (if (< c sz)
                                  (begin
                                    (if (qr-module? qr r c)
                                        (painter-quad! p (* (+ c quiet) cell) (* (+ r quiet) cell)
                                                       (+ cell 0.4) (+ cell 0.4) #x111111FF 0.0))
                                    (cloop (+ c 1)))))
                            (rloop (+ r 1))))))
                  (painter-text! p "QR" 82.0 86.0 18.0 #x888888FF 60.0)))))))

    (define (build-nune-login-modal dark-sig auth)
      (let* ((open-sig (nune-auth-open-sig auth))
            (tab-sig (nune-auth-tab-sig auth))
            (user-sig (nune-auth-user-sig auth))
            (status-sig (nune-auth-status-sig auth))
            (close! (lambda ()
                      (nune-auth-qr-seq-set! auth (+ (nune-auth-qr-seq auth) 1))
                      (nune-auth-attempt-seq-set! auth (+ (nune-auth-attempt-seq auth) 1))
                      (signal-set! (nune-auth-busy-sig auth) #f)
                      (signal-set! open-sig #f))))
        `(box (position absolute pos-x 0 pos-y 0 width 0 height 0)
           ,(ui-show open-sig
              (lambda ()
                (let* ((ws (untrack (lambda () (signal-get window-size-signal))))
                       (ww (let ((v (vector-ref ws 0))) (if (> v 0.0) v 1180.0)))
                       (wh (let ((v (vector-ref ws 1))) (if (> v 0.0) v 720.0))))
                  (portal 0 0 ww wh
                    `(box (flex 1 align center justify center bg #x000000A8
                           on-key-down ,(lambda (ev)
                                          (if (= (car ev) KEY-ESCAPE)
                                              (begin (close!) 'stop)
                                              #f)))
                       (box (width 420 direction column gap 16 padding 24
                             bg ,(lambda () (zune-color dark-sig 'surface))
                             border-width 1.0 border-color ,(lambda () (zune-color dark-sig 'border))
                             shadow-color #x00000099 shadow-blur 32.0)
                   ;; Title Row
                   (box (direction row align center justify space-between)
                     (box (direction row align center gap 8)
                       (box (width 6 height 18 bg ,ZUNE-ORANGE bg2 ,ZUNE-MAGENTA grad-dir 0))
                       (text (font-size 16.0 weight 700 wrap none
                              color ,(lambda () (zune-color dark-sig 'text)))
                             "网易云音乐账号"))
                     ,(pressable (lambda (_) (close!))
                        (lambda (h _a _f)
                          `(box (width 28 height 28 align center justify center
                                 bg ,(lambda () (if (signal-get h) (zune-color dark-sig 'hover) 0)))
                             (text (font-size 14.0 weight 700 wrap none
                                    color ,(lambda () (zune-color dark-sig 'muted))) "×")))))

                   ;; Logged-in View vs Login Tabs
                   ,(ui-show (make-computed (lambda () (and (signal-get user-sig) #t)))
                      (lambda ()
                        `(box (direction column gap 14 padding (8 0))
                           (text (font-size 18.0 weight 600 wrap none
                                  color ,(lambda () (zune-color dark-sig 'text)))
                                 ,(lambda ()
                                    (let ((u (signal-get user-sig)))
                                      (if u (string-append "已登录：" (list-ref u 1)) ""))))
                           (text (font-size 12.0 wrap none
                                  color ,(lambda () (zune-color dark-sig 'muted)))
                                 ,(lambda ()
                                    (let ((u (signal-get user-sig)))
                                      (if (and u (> (list-ref u 2) 0))
                                          "当前状态：黑胶 VIP 会员（可播放 VIP 完整曲目）"
                                          "当前状态：普通用户（VIP 曲目仅支持试听）"))))
                           ,(pressable (lambda (_) (nune-auth-logout! auth))
                              (lambda (h _a _f)
                                `(box (height 34 align center justify center
                                       bg ,(lambda () (if (signal-get h) ZUNE-MAGENTA ZUNE-ORANGE)))
                                   (text (font-size 12.0 weight 700 wrap none color #xFFFFFFFF)
                                         "退出登录")))))))

                   ,(ui-show (make-computed (lambda () (not (signal-get user-sig))))
                      (lambda ()
                        `(box (direction column gap 14)
                           (box (direction row gap 20)
                             ,(auth-tab-btn dark-sig auth 'qr "扫码登录")
                             ,(auth-tab-btn dark-sig auth 'sms "验证码登录")
                             ,(auth-tab-btn dark-sig auth 'pwd "账号密码"))

                           ;; Tab 1: QR Code
                           ,(ui-show (make-computed (lambda () (eq? (signal-get tab-sig) 'qr)))
                              (lambda ()
                                `(box (direction column align center gap 12 padding (6 0))
                                   ,(qr-canvas-view auth)
                                   (text (font-size 12.0 wrap none
                                          color ,(lambda () (zune-color dark-sig 'muted)))
                                         ,(lambda () (signal-get (nune-auth-qr-status-sig auth))))
                                   ,(pressable (lambda (_) (start-qr-login! auth))
                                      (lambda (h _a _f)
                                        `(box (height 30 padding (0 16) align center justify center
                                               bg ,(lambda () (if (signal-get h)
                                                                  (zune-color dark-sig 'hover)
                                                                  (zune-color dark-sig 'bg)))
                                               border-width 1.0
                                               border-color ,(lambda () (zune-color dark-sig 'border)))
                                           (text (font-size 11.0 weight 700 wrap none
                                                  color ,(lambda () (zune-color dark-sig 'text)))
                                                 "刷新二维码")))))))

                           ;; Tab 2: SMS Captcha
                           ,(ui-show (make-computed (lambda () (eq? (signal-get tab-sig) 'sms)))
                              (lambda ()
                                `(box (direction column gap 10)
                                   ,(ui-text-input (nune-auth-phone-buf auth) "输入手机号（+86）")
                                   (box (direction row gap 8 align center)
                                     (box (flex 1)
                                       ,(ui-text-input (nune-auth-code-buf auth) "输入短信验证码"))
                                     ,(pressable (lambda (_) (send-sms-code! auth))
                                        (lambda (h _a _f)
                                          `(box (height 34 padding (0 12) align center justify center
                                                 bg ,(lambda () (if (signal-get h)
                                                                    (zune-color dark-sig 'hover)
                                                                    (zune-color dark-sig 'bg)))
                                                 border-width 1.0
                                                 border-color ,(lambda () (zune-color dark-sig 'border)))
                                             (text (font-size 11.0 weight 700 wrap none
                                                    color ,(lambda () (zune-color dark-sig 'text)))
                                                   ,(lambda ()
                                                      (let ((cd (signal-get (nune-auth-sms-cooldown-sig auth))))
                                                        (if (> cd 0)
                                                            (string-append (number->string cd) "s")
                                                            "获取验证码"))))))))
                                   ,(pressable (lambda (_) (submit-captcha-login! auth))
                                      (lambda (h _a _f)
                                        `(box (height 34 align center justify center
                                               bg ,(lambda () (if (signal-get h) ZUNE-ORANGE ZUNE-MAGENTA)))
                                           (text (font-size 12.0 weight 700 wrap none color #xFFFFFFFF)
                                                 "验证码登录")))))))

                           ;; Tab 3: Phone / Email + Password
                           ,(ui-show (make-computed (lambda () (eq? (signal-get tab-sig) 'pwd)))
                              (lambda ()
                                `(box (direction column gap 10)
                                   ,(ui-text-input (nune-auth-acct-buf auth) "手机号或网易邮箱")
                                   ,(ui-password-input (nune-auth-pass-buf auth) "登录密码")
                                   ,(pressable (lambda (_) (submit-password-login! auth))
                                      (lambda (h _a _f)
                                        `(box (height 34 align center justify center
                                               bg ,(lambda () (if (signal-get h) ZUNE-ORANGE ZUNE-MAGENTA)))
                                           (text (font-size 12.0 weight 700 wrap none color #xFFFFFFFF)
                                                 "账号密码登录")))))))

                           (text (font-size 11.0 wrap none color ,ZUNE-ORANGE)
                                 ,(lambda () (signal-get status-sig)))))))))))))))
))
