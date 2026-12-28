(in-package #:dagger)

;; Paths contain the newest selection first. A materialized handle instead
;; holds its opaque ID. Only leaf operations need to contact the engine.
(defstruct (node (:constructor node (kind path))) kind path)
(defmethod print-object ((value node) stream)
  (print-unreadable-object (value stream :type t)
    (write-string (node-kind value) stream)))

(defun expect (value type)
  (unless (and (node-p value) (or (equal type "Node") (equal (node-kind value) type)))
    (error "Expected a Dagger ~A object" type))
  value)

(defun lisp-name (text)
  ;; Split camelCase and acronym boundaries while preserving HTTP as one word.
  (with-output-to-string (out)
    (loop for i below (length text) for ch = (char text i)
          for prior = (and (plusp i) (char text (1- i)))
          for next = (and (< (1+ i) (length text)) (char text (1+ i)))
          do (when (and prior (upper-case-p ch)
                        (or (lower-case-p prior) (digit-char-p prior)
                            (and (upper-case-p prior) next (lower-case-p next))))
               (write-char #\- out))
             (write-char (if (char= ch #\_) #\- (char-upcase ch)) out))))

(defun argument-value (type value expected)
  (let ((base (string-right-trim "!" type)))
    (cond
      ((eq value :null)
       (unless (equal base type) (error "~A cannot be null" type))
       :null)
      ((char= (char base 0) #\[)
       (unless (listp value) (error "Expected a list for ~A" type))
       (let ((inner (subseq base 1 (1- (length base)))))
         (mapcar (lambda (v) (argument-value inner v expected)) value)))
      (expected (expect value expected))
      ((equal base "ID") (unless (or (stringp value) (node-p value)) (error "Expected ID")) value)
      ((equal base "String") (check-type value string) value)
      ((equal base "Int") (check-type value integer) value)
      ((equal base "Float") (check-type value real) (float value 1d0))
      ((equal base "Boolean")
       (ecase value ((t :true) :true) ((nil :false) :false)))
      ((assoc base *enums* :test #'equal)
       (let ((name (if (keywordp value) (substitute #\_ #\- (symbol-name value)) value)))
         (unless (member name (cdr (assoc base *enums* :test #'equal)) :test #'equal)
           (error "Invalid ~A enum value ~S" base name))
         name))
      ;; Custom scalars and input objects use their GraphQL JSON representation.
      (t value))))

(defun arguments (specs options)
  (when (oddp (length options)) (error "Unpaired GraphQL keyword argument"))
  (let ((args nil))
    (loop for (key value) on options by #'cddr
          for spec = (assoc key specs)
          do (unless spec (error "Unknown GraphQL argument ~S" key))
             (destructuring-bind (keyword name type expected required) spec
               (declare (ignore keyword required))
               (when (assoc name args :test #'equal) (error "Duplicate argument ~A" key))
               (push (list name type (argument-value type value expected)) args)))
    (loop for (key name type expected required) in specs
          when (and required (not (assoc name args :test #'equal)))
            do (error "Missing required argument ~A" key))
    (nreverse args)))

(defun reference-path (parent)
  (when parent
    (if (stringp (node-path parent))
        (list (list :node (node-kind parent) (list "id" "ID!" (node-path parent))))
        (node-path parent))))

(defvar *resolved-ids* nil)
(defun wire-value (value)
  (cond ((node-p value) (or (gethash value *resolved-ids*)
                            (setf (gethash value *resolved-ids*) (id value))))
        ((consp value) (mapcar #'wire-value value))
        (t value)))

(defun resolve (path &optional (selection ""))
  (let ((variables (jso)) (declarations nil) (keys nil) (index 0)
        (*resolved-ids* (or *resolved-ids* (make-hash-table :test #'eq))))
    (loop for (field . args) in path do
      (when (eq field :node)
        (setf selection (format nil "... on ~A{~A}" (pop args) selection)
              field "node"))
      (push field keys)
      (let ((params
              (loop for (name type value) in args
                    for key = (format nil "v~D" (incf index))
                    do (push (format nil "$~A:~A" key type) declarations)
                       (setf (getjso key variables) (wire-value value))
                    collect (format nil "~A:$~A" name key))))
        (setf selection (format nil "~A~@[~A~]~@[~A~]" field
                                (when params (format nil "(~{~A~^,~})" params))
                                (unless (zerop (length selection)) (format nil "{~A}" selection))))))
    (let* ((document (format nil "query~@[~A~]{~A}"
                             (when declarations (format nil "(~{~A~^,~})" declarations))
                             selection))
           (data (query document variables)))
      (dolist (key keys data)
        (multiple-value-bind (next found) (getjso key data)
          (unless found
            (error 'query-error :status 200 :messages (list (format nil "Missing field ~A" key))))
          (when (eq next :null) (return :null))
          (setf data next))))))

(defun id (object)
  "Return the object's session-local ID. This does not force lazy container execution."
  (if (stringp (node-path object)) (node-path object)
      (resolve (cons '("id") (node-path object)))))

(defun materialized (data)
  (unless (eq :null data)
    (node (getjso "__typename" data) (getjso "id" data))))

(defun call-field (parent field type kind specs options)
  (let* ((args (arguments specs options))
         (path (cons (cons field args) (reference-path parent)))
         (listp (char= (char type 0) #\[)))
    (cond
      ((eq kind :value)
       (let ((answer (resolve path)))
         (if (and (equal answer :null) (char= (char type (1- (length type))) #\!))
             (error 'query-error :status 200 :messages (list (format nil "Null ~A" field)))
             answer)))
      ((or listp (eq kind :interface))
       (let ((data (resolve path "__typename id")))
         (cond ((eq data :null) nil)
               (listp (mapcar #'materialized data))
               (t (materialized data)))))
      (t (node (string-right-trim "!" type) path)))))

(defun install-field (spec)
  (destructuring-bind (owner field type kind &rest args) spec
    (let* ((name (format nil "~A.~A" (lisp-name owner) (lisp-name field)))
           (symbol (intern name :dagger.api))
           (specs (loop for arg in args collect
                    (cons (intern (lisp-name (first arg)) :keyword) arg))))
      (setf (symbol-function symbol)
            (if (equal owner "Query")
                (lambda (&rest options) (call-field nil field type kind specs options))
                (lambda (receiver &rest options)
                  (call-field (expect receiver owner) field type kind specs options))))
      (setf (documentation symbol 'function)
            (format nil "~A.~A(~{~A~^, ~}) -> ~A" owner field
                     (loop for (key nil arg-type expected required) in specs collect
                      (format nil ":~A ~A~@[ (~A)~]~:[~; required~]" key arg-type expected required))
                    type))
      (export symbol :dagger.api)
      symbol)))

(let ((seen (make-hash-table)))
  (dolist (spec *fields*)
    (let ((symbol (install-field spec)))
      (when (gethash symbol seen) (error "Generated name collision ~A" symbol))
      (setf (gethash symbol seen) t))))
