#lang reader SRFI-105

;; webview.rkt : a web page inside a window of racket/gui
;; the web engine is WebKitGTK 4.1 (Linux , GTK 3 like racket/gui) , called by the FFI of Racket

(module webview racket/gui

  ;; -> is in Scheme+ and in ffi/unsafe : here it is the one of the FFI , that _fun needs
  (require (except-in Scheme+ ->))
  (require ffi/unsafe)
  (require racket/runtime-path)

  (declare-literal ->) ; the parser of Scheme+ leaves the -> of _fun as it is written

  (provide web-panel% set-preferred-languages!)

  {libwebkit <+ (ffi-lib "libwebkit2gtk-4.1" '("0"))}
  {libgtk <+ (ffi-lib "libgtk-3" '("0"))}
  {libgio <+ (ffi-lib "libgio-2.0" '("0"))}
  {libgobject <+ (ffi-lib "libgobject-2.0" '("0"))}
  {libglib <+ (ffi-lib "libglib-2.0" '("0"))}
  {libjsc <+ (ffi-lib "libjavascriptcoregtk-4.1" '("0"))}

  ;; the C functions
  {webkit_web_view_load_uri := (get-ffi-obj "webkit_web_view_load_uri" libwebkit (_fun _pointer _string -> _void))}
  {webkit_web_view_reload := (get-ffi-obj "webkit_web_view_reload" libwebkit (_fun _pointer -> _void))}
  {gtk_fixed_put := (get-ffi-obj "gtk_fixed_put" libgtk (_fun _pointer _pointer _int _int -> _void))}
  {gtk_widget_set_size_request := (get-ffi-obj "gtk_widget_set_size_request" libgtk (_fun _pointer _int _int -> _void))}
  {gtk_widget_show := (get-ffi-obj "gtk_widget_show" libgtk (_fun _pointer -> _void))}
  {gtk_widget_destroy := (get-ffi-obj "gtk_widget_destroy" libgtk (_fun _pointer -> _void))}
  {webkit_web_context_get_default :=
    (get-ffi-obj "webkit_web_context_get_default" libwebkit (_fun -> _pointer))}
  {webkit_web_context_get_website_data_manager :=
    (get-ffi-obj "webkit_web_context_get_website_data_manager" libwebkit (_fun _pointer -> _pointer))}
  {webkit_website_data_manager_get_cookie_manager :=
    (get-ffi-obj "webkit_website_data_manager_get_cookie_manager" libwebkit (_fun _pointer -> _pointer))}
  {webkit_cookie_manager_set_persistent_storage :=
    (get-ffi-obj "webkit_cookie_manager_set_persistent_storage" libwebkit (_fun _pointer _path _int -> _void))}
  {webkit_web_context_set_preferred_languages :=
    (get-ffi-obj "webkit_web_context_set_preferred_languages" libwebkit (_fun _pointer (_list i _string) -> _void))}
  {webkit_web_view_new_with_user_content_manager :=
    (get-ffi-obj "webkit_web_view_new_with_user_content_manager" libwebkit (_fun _pointer -> _pointer))}
  {webkit_user_content_manager_new := (get-ffi-obj "webkit_user_content_manager_new" libwebkit (_fun -> _pointer))}
  {webkit_user_content_manager_add_filter :=
    (get-ffi-obj "webkit_user_content_manager_add_filter" libwebkit (_fun _pointer _pointer -> _void))}
  {webkit_user_content_filter_store_new :=
    (get-ffi-obj "webkit_user_content_filter_store_new" libwebkit (_fun _path -> _pointer))}
  ;; the callback of a GAsyncReadyCallback : the source object , the GAsyncResult , the user data
  {_async-ready-callback <+ (_fun _pointer _pointer _pointer -> _void)}
  {webkit_user_content_filter_store_save_from_file :=
    (get-ffi-obj "webkit_user_content_filter_store_save_from_file" libwebkit
                 (_fun _pointer _string _pointer _pointer _async-ready-callback _pointer -> _void))}
  {webkit_user_content_filter_store_save_from_file_finish :=
    (get-ffi-obj "webkit_user_content_filter_store_save_from_file_finish" libwebkit
                 (_fun _pointer _pointer _pointer -> _pointer))}
  ;; the handler of the signal load-changed of a web view : the web view , the event , the user data
  {_load-changed-callback <+ (_fun _pointer _int _pointer -> _void)}
  ;; connect a handler to a signal of a GObject : the object , the name of the signal , the handler , the user data ,
  ;; the function that frees the user data , the flags
  {g_signal_connect_data :=
    (get-ffi-obj "g_signal_connect_data" libgobject
                 (_fun _pointer _string _load-changed-callback _pointer _pointer _int -> _ulong))}
  {WEBKIT_LOAD_FINISHED <+ 3} ; the last event of a loading , also when it failed
  ;; call a JavaScript function in the page : the web view , the body of the function , its length (-1 : it ends with
  ;; NUL) , no arguments , no world , no source URI , no cancellable , the callback and its data ; if the function
  ;; returns a promise , WebKit waits for its value
  {webkit_web_view_call_async_javascript_function :=
    (get-ffi-obj "webkit_web_view_call_async_javascript_function" libwebkit
                 (_fun _pointer _string _intptr _pointer _pointer _pointer _pointer _async-ready-callback _pointer
                       -> _void))}
  ;; the value returned by the function (a JSCValue) , or NULL if it failed
  {webkit_web_view_call_async_javascript_function_finish :=
    (get-ffi-obj "webkit_web_view_call_async_javascript_function_finish" libwebkit
                 (_fun _pointer _pointer _pointer -> _pointer))}
  ;; the text of a JSCValue , a string of C to free with g_free
  {jsc_value_to_string := (get-ffi-obj "jsc_value_to_string" libjsc (_fun _pointer -> _pointer))}
  {g_free := (get-ffi-obj "g_free" libglib (_fun _pointer -> _void))}
  {g_file_new_for_path := (get-ffi-obj "g_file_new_for_path" libgio (_fun _path -> _pointer))}
  ;; run JavaScript in the page : the length -1 for a string ending with NUL , no world , no source URI ,
  ;; no cancellable , no callback (the result is not used)
  {webkit_web_view_evaluate_javascript :=
    (get-ffi-obj "webkit_web_view_evaluate_javascript" libwebkit
                 (_fun _pointer _string _intptr _pointer _pointer _pointer _pointer _pointer -> _void))}

  ;; the languages asked to the sites (the header Accept-Language) , in order of preference : ("fr" "en")
  ;; for WebKit , the list ends with NULL (#f)
  (define (set-preferred-languages! languages)
    (webkit_web_context_set_preferred_languages (webkit_web_context_get_default) (append languages (list #f))))

  ;; WebKit keeps the cookies in memory only : the choices made on the sites (the consent to the cookies ...) would be
  ;; asked again at each start. They are kept in ~/.local/share/mistral/cookies.sqlite
  {cookie-directory <+ (build-path (find-system-path 'home-dir) ".local" "share" "mistral")}
  (make-directory* cookie-directory)
  {WEBKIT_COOKIE_PERSISTENT_STORAGE_SQLITE <+ 1}
  (webkit_cookie_manager_set_persistent_storage
   (webkit_website_data_manager_get_cookie_manager
    (webkit_web_context_get_website_data_manager (webkit_web_context_get_default)))
   (build-path cookie-directory "cookies.sqlite")
   WEBKIT_COOKIE_PERSISTENT_STORAGE_SQLITE)

  ;; the blocking of the advertisements : the rules of ad-block.json (the format of the content blockers of WebKit ,
  ;; as in Safari) block the domains of the advertising networks , when another site calls them
  ;; all the web views share this user content manager , that has the filter of the rules
  {content-manager <+ (webkit_user_content_manager_new)}
  (define-runtime-path ad-block-rules "ad-block.json")
  ;; WebKit compiles the rules in this directory , and calls the callback when it is done
  {filter-store <+ (webkit_user_content_filter_store_new (build-path cookie-directory "content-filters"))}
  {filter-ready <+ (make-semaphore 0)}
  ;; the callback is kept in a variable : the garbage collector must not free it before WebKit calls it
  {filter-saved <+ (lambda (store result user-data)
                     {filter <+ (webkit_user_content_filter_store_save_from_file_finish store result #f)}
                     (when filter ; #f if the rules are wrong
                       (webkit_user_content_manager_add_filter content-manager filter))
                     (semaphore-post filter-ready))}
  (webkit_user_content_filter_store_save_from_file filter-store "mistral-ad-block" (g_file_new_for_path ad-block-rules)
                                                   #f filter-saved #f)
  ;; the pages are loaded after the filter is ready (at most 5 s)
  (void (yield (choice-evt filter-ready (alarm-evt {(current-inexact-milliseconds) + 5000})))) ; the value would be printed

  ;; a panel that shows the web page of url
  ;; the client area of a panel of racket/gui is a GtkFixed : the web view of WebKit is put in it ,
  ;; and it takes the size of the panel each time the panel changes size
  (define web-panel%
    (class panel%
      ;; lazy : the page is loaded only at the first call of load-once (when its tab is shown the first time)
      ;; script : JavaScript run in the page after its loading , to choose a view the URL can not give
      ;; (a button to click) ; it is run several times , because the page builds itself after its loading :
      ;; the script must do nothing if the element is not there yet , and be harmless if it is run again
      (init-field url [lazy #f] [script #f])
      (super-new)

      (define view (webkit_web_view_new_with_user_content_manager content-manager))
      (define loaded #f)
      (define closed #f) ; the web view is destroyed : nothing must use it any more

      (gtk_fixed_put (send this get-client-handle) view 0 0)
      (gtk_widget_show view)

      ;; the procedures to call once , when the page is loaded the first time
      (define waiting '())

      ;; call proc (without argument) when the page is loaded the first time
      (define/public (after-loading proc)
        {waiting <- (cons proc waiting)})

      ;; when a loading ends : run the script at these times (in milliseconds) , and call the waiting procedures
      (define (page-loaded)
        (when script
          (for-each (lambda (delay)
                      (new timer% [interval delay] [just-once? #t]
                           [notify-callback (lambda ()
                                              (unless closed
                                                (webkit_web_view_evaluate_javascript view script -1 #f #f #f #f #f)))]))
                    '(500 2000 5000 10000)))
        {procs <+ (reverse waiting)}
        {waiting <- '()}
        (for-each (lambda (proc) (proc)) procs))

      ;; the handler is kept in a field : the garbage collector must not free it while WebKit can call it ;
      ;; it is called by GTK : the work is queued for the eventspace of racket/gui
      (define load-changed
        (lambda (web-view event user-data)
          (when (and {event = WEBKIT_LOAD_FINISHED} (not closed))
            (queue-callback page-loaded))))
      (g_signal_connect_data view "load-changed" load-changed #f #f 0)

      ;; load the page , if it is not already loaded
      (define/public (load-once)
        (unless (or loaded closed)
          {loaded <- #t}
          (webkit_web_view_load_uri view url)))

      (unless lazy
        (load-once))

      (define/override (on-size width height)
        (gtk_widget_set_size_request view width height))

      ;; load another page
      (define/public (load new-url)
        (unless closed
          {url <- new-url}
          {loaded <- #t}
          (webkit_web_view_load_uri view url)))

      ;; the callbacks of the calls of JavaScript not yet ended : kept here , so that the garbage collector does not free
      ;; them while WebKit can call them
      (define pending '())

      ;; call the JavaScript function of body (it can return a promise) in the page , then (proc text) with the text of
      ;; its value , or #f if it failed
      (define/public (call-javascript body proc)
        (define (ended source result user-data)
          {value <+ (webkit_web_view_call_async_javascript_function_finish view result #f)}
          {text <+ (and value
                        ($+> {c-string <+ (jsc_value_to_string value)}
                             {copy <+ (cast c-string _pointer _string/utf-8)} ; a string of Racket
                             (g_free c-string)
                             copy))}
          {pending <- (remq ended pending)}
          (queue-callback (lambda () (proc text))))
        (if closed
            (proc #f)
            (begin
              {pending <- (cons ended pending)}
              (webkit_web_view_call_async_javascript_function view body -1 #f #f #f #f ended #f))))

      ;; destroy the web view : its page stops ; the panel must not be shown any more
      (define/public (close)
        (unless closed
          {closed <- #t}
          (gtk_widget_destroy view)))

      (define/public (reload)
        (unless closed
          (webkit_web_view_reload view)))))

  ) ; end module
