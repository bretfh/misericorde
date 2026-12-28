(in-package #:dagger)
(eval-when (:compile-toplevel :load-toplevel :execute) (require "miser-socket"))

(define-condition dagger-error (error) ())
(define-condition session-error (dagger-error)
  ((reason :initarg :reason :reader reason))
  (:report (lambda (error stream) (write-string (reason error) stream))))
(define-condition query-error (dagger-error)
  ((status :initarg :status :reader http-status)
   (messages :initarg :messages :reader error-messages))
  (:report (lambda (error stream)
             (format stream "Dagger HTTP ~D: ~{~A~^, ~}"
                     (http-status error) (error-messages error)))))
(define-condition exec-error (query-error)
  ((stderr :initarg :stderr :reader exec-stderr)
   (code :initarg :code :reader exec-exit-code))
  (:report (lambda (error stream)
             (format stream "Dagger exec~@[ (exit ~D)~]: ~{~A~^, ~}~@[~%~A~]"
                     (exec-exit-code error) (error-messages error) (exec-stderr error)))))

(defstruct (session (:constructor %session (port token)))
  port token)
(defmethod print-object ((value session) stream)
  (print-unreadable-object (value stream :type t)
    (format stream "127.0.0.1:~D" (session-port value))))

(defvar *session* nil)
(defun session (port token)
  (let ((port (if (stringp port) (ignore-errors (parse-integer port)) port)))
    (unless (and (typep port '(integer 1 65535)) (stringp token) (plusp (length token)))
      (error 'session-error :reason "Expected a Dagger session. Run under dagger api with-session."))
    (%session port token)))

(defun environment-session ()
  (session (miser-sys:getenv "DAGGER_SESSION_PORT") (miser-sys:getenv "DAGGER_SESSION_TOKEN")))

(defmacro with-session ((&key port token) &body body)
  "Reuse a CLI-provided session, or bind a supplied loopback port and token."
  `(let ((*session* ,(if (or port token) `(session ,port ,token)
                         '(or *session* (environment-session)))))
     ,@body))

(defun credentials (token)
  ;; Session tokens are ASCII. HTTP Basic uses the token as the username.
  (let ((text (concatenate 'string token ":"))
        (alphabet "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"))
    (with-output-to-string (out)
      (loop for i from 0 below (length text) by 3
            for count = (min 3 (- (length text) i))
            for bits = (loop for j below count sum
                         (ash (char-code (char text (+ i j))) (* 8 (- 2 j))))
            do (dotimes (k 4)
                 (write-char (if (> k count) #\=
                                 (char alphabet (ldb (byte 6 (* 6 (- 3 k))) bits)))
                             out))))))

(defun utf8-length (text)
  (loop for ch across text for code = (char-code ch)
        sum (cond ((< code 128) 1) ((< code 2048) 2) ((< code 65536) 3) (t 4))))

(defun response-data (response status)
  (let ((errors (getjso "errors" response)))
    (when (or errors (/= status 200))
      (let ((messages (or (loop for e in errors collect (getjso "message" e))
                          '("Request failed"))))
        (dolist (e errors)
          (let ((details (getjso "extensions" e)))
            (when (typep details 'st-json:jso)
              (let ((stderr (getjso "stderr" details))
                    (code (getjso "exitCode" details)))
                (when (or (stringp stderr) (integerp code))
                  (error 'exec-error :status status :messages messages
                         :stderr (and (stringp stderr) stderr)
                         :code (and (integerp code) code)))))))
        (error 'query-error :status status :messages messages)))
    (or (getjso "data" response)
        (error 'query-error :status status :messages '("Response has no data")))))

(defun send-query (session body)
  ;; One HTTP/1.0 response per connection. Dagger's session (including its
  ;; object handles) spans requests, independently of HTTP connection lifetime.
  (let ((port (session-port session)))
    (miser-socket:with-socket
        (socket (miser-socket:tcp-connect "127.0.0.1" port :timeout 5))
      (let ((stream (miser-socket:socket-stream socket)) (*read-eval* nil))
        (flet ((header (line &rest args)
                 (apply #'format stream line args)
                 (write-char #\Return stream)
                 (write-char #\Newline stream)))
          (header "POST /query HTTP/1.0")
          (header "Host: 127.0.0.1:~A" port)
          (header "Authorization: Basic ~A" (credentials (session-token session)))
          (header "Content-Type: application/json")
          (header "Content-Length: ~D" (utf8-length body))
          (header "Connection: close")
          (header ""))
        (write-string body stream)
        (finish-output stream)
        (let* ((line (read-line stream))
               (status (parse-integer line :start (position #\Space line) :junk-allowed t)))
          (loop until (zerop (length (string-right-trim '(#\Return) (read-line stream)))))
          (response-data
           (handler-case (read-json stream)
             (st-json:json-error ()
               (error 'query-error :status status :messages '("Expected a JSON response"))))
           status))))))

(defun query (document &optional (variables (jso)))
  "Execute a GraphQL document using the active Dagger session."
  (handler-case
      (send-query (or *session* (environment-session))
                  (write-json-to-string (jso "query" document "variables" variables)))
    (miser-socket:socket-error (e) (error 'session-error :reason (princ-to-string e)))
    (end-of-file () (error 'session-error :reason "Dagger closed the connection early."))))
