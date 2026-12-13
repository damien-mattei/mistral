#lang reader SRFI-105

;; config.rkt : the spots chosen for the tabs of Windguru and Winds-Up , kept in ~/.config/mistral/spots.rktd
;; (or $XDG_CONFIG_HOME/mistral/spots.rktd)
;; the choice is an association list : ((windguru (title id) ...) (winds-up (title id) ...)) ; title is the title of
;; the tab , id the number of the spot on the site
;; open-config-window : the window Config , to choose the spots in the lists of data/ (made by tools/make-spot-lists.rkt)

(module config racket/gui

  (require Scheme+)
  (require racket/runtime-path)

  (provide default-spots read-spots save-spots! spots-of spots-file open-config-window)

  ;; the spots when nothing is saved
  {default-spots <+ '((windguru ("Almanarre" 501010)
                                ("Balistra" 48678)
                                ("Piantarella" 17)
                                ("Santa Manza" 66390)
                                ("Tonnara" 30035))
                      (winds-up ("Almanarre" 2) ; Salin des Pesquiers
                                ("Balistra" 1693)
                                ("Cannes" 11) ; Cannes Ouest
                                ("Santa Manza" 1549)
                                ("Tonnara" 51)
                                ("Six Fours - Le Brusc" 49)
                                ("Fréjus" 6) ; Saint Aygulf
                                ("Marseille" 44) ; Pointe Rouge Digue
                                ("St Cyr les Lecques" 14)))}

  {sites <+ '(windguru winds-up)}

  ;; the file of the choice
  (define (spots-file)
    {config-home <+ (or (getenv "XDG_CONFIG_HOME")
                        (build-path (find-system-path 'home-dir) ".config"))}
    (build-path config-home "mistral" "spots.rktd"))

  ;; is it a list of (title id) ?
  (define (spot-list? l)
    (and (list? l)
         (andmap (lambda (spot)
                   (and (list? spot) {(length spot) = 2} (string? (first spot)) (exact-nonnegative-integer? (second spot))))
                 l)))

  ;; the spots of site in the choice , else the default ones
  (define (spots-of choice site)
    {entry <+ (assq site choice)}
    (if (and entry (spot-list? (cdr entry)))
        (cdr entry)
        (cdr (assq site default-spots))))

  ;; the saved choice , else the default one (also if the file can not be read)
  (define (read-spots)
    {file <+ (spots-file)}
    {choice <+ (if (file-exists? file)
                   (with-handlers ((exn:fail? (lambda (e) '())))
                     (call-with-input-file file read))
                   '())}
    (map (lambda (site) (cons site (spots-of (if (list? choice) choice '()) site))) sites))

  ;; save the choice : the file is written whole , then put in place
  (define (save-spots! choice)
    {file <+ (spots-file)}
    (make-directory* (path-only file))
    (call-with-atomic-output-file file
      (lambda (out tmp-path)
        (fprintf out ";; the spots of the tabs of Mistral : (site (title id) ...)\n")
        (pretty-write (map (lambda (site) (cons site (spots-of choice site))) sites) out))))

  ;; the lists of the spots on the coast of the Mediterranean , by country : ((("English" "French") (name id lat lon) ...) ...)
  (define-runtime-path data "data")

  (define (spot-lists site)
    {file <+ (build-path data (if (eq? site 'windguru) "spots-windguru.rktd" "spots-winds-up.rktd"))}
    (if (file-exists? file)
        (call-with-input-file file read)
        '()))

  ;; the window Config : parent is the window of Mistral , language the language of the system , and (on-ok choice) is
  ;; called with the new choice when OK is pressed , after the choice is saved
  (define (open-config-window parent language on-ok)

    {french? <+ (string=? language "fr")}
    (define (text french english) (if french? french english))

    ;; the choice being made : a copy , changed by the buttons , kept only by OK
    {working <+ (make-hasheq (map (lambda (site) (cons site (spots-of (read-spots) site))) sites))}
    {lists <+ (make-hasheq (map (lambda (site) (cons site (spot-lists site))) sites))}

    (define (site) (if {(send site-box get-selection) = 0} 'windguru 'winds-up))

    ;; the countries of the site , and the spots shown in the list (those of the country whose name holds the text)
    (define (countries) (hash-ref lists (site)))
    {shown <+ '()}

    (define (country-name country) (if french? (second (car country)) (first (car country))))

    (define (fill-countries)
      {names <+ (map country-name (countries))}
      (send country-choice clear)
      (for-each (lambda (name) (send country-choice append name)) names)
      ;; France first , if the site has it
      {france <+ (index-of (map (lambda (country) (first (car country))) (countries)) "France")}
      (when (pair? names)
        (send country-choice set-selection (or france 0)))
      (fill-spots))

    (define (fill-spots)
      {i <+ (send country-choice get-selection)}
      {search <+ (string-downcase (send search-field get-value))}
      {shown <- (if (and i (pair? (countries)))
                    (filter (lambda (spot) (string-contains? (string-downcase (first spot)) search))
                            (cdr (list-ref (countries) i)))
                    '())}
      (send spot-list set (map first shown) (map (lambda (spot) (number->string (second spot))) shown)))

    (define (fill-tabs [selection #f])
      {tabs <+ (hash-ref working (site))}
      (send tab-list set (map first tabs))
      (when (and selection {0 <= selection} {selection < (length tabs)})
        (send tab-list set-selection selection)))

    (define (set-tabs! tabs [selection #f])
      (hash-set! working (site) tabs)
      (fill-tabs selection))

    ;; add the selected spots at the end of the tabs , if they are not there yet
    (define (add-spots)
      {tabs <+ (hash-ref working (site))}
      {added <+ (filter (lambda (spot) (not (assoc (first spot) (map reverse tabs))))
                      (map (lambda (i) (list (second (list-ref shown i)) (first (list-ref shown i))))
                           (send spot-list get-selections)))}
      ;; added : (id name) ; the tabs : (name id)
      (set-tabs! (append tabs (map reverse added))))

    (define (remove-tab)
      {i <+ (send tab-list get-selection)}
      (when i
        {tabs <+ (hash-ref working (site))}
        (set-tabs! (append (take tabs i) (drop tabs {i + 1})) (min i {(length tabs) - 2}))))

    ;; move the selected tab by delta (-1 : up , 1 : down)
    (define (move-tab delta)
      {i <+ (send tab-list get-selection)}
      {tabs <+ (hash-ref working (site))}
      (when (and i {0 <= i + delta} {i + delta < (length tabs)})
        {v <+ (list->vector tabs)}
        {moved <+ {v[i]}}
        {v[i] <- {v[i + delta]}}
        {v[i + delta] <- moved}
        (set-tabs! (vector->list v) {i + delta})))

    {dialog <+ (new dialog% [label (text "Configuration des spots" "Spots configuration")] [parent parent]
                            [width 760] [height 560])}

    {site-box <+ (new radio-box% [parent dialog] [label (text "Site" "Site")] [choices '("Windguru" "Winds-Up")]
                                 [style '(horizontal)]
                                 [callback (lambda (box event) (fill-countries) (fill-tabs))])}

    {columns <+ (new horizontal-panel% [parent dialog])}

    ;; at the left : the spots of a country
    {left <+ (new vertical-panel% [parent columns])}
    {country-choice <+ (new choice% [parent left] [label (text "Pays" "Country")] [choices '()]
                                    [callback (lambda (choice event) (fill-spots))])}
    {search-field <+ (new text-field% [parent left] [label (text "Chercher" "Search")]
                                      [callback (lambda (field event) (fill-spots))])}
    {spot-list <+ (new list-box% [parent left] [label #f] [choices '()] [style '(extended column-headers)]
                                 [columns (list "Spot" (text "Numéro" "Number"))])}
    (send spot-list set-column-width 0 230 50 1000)
    (new button% [parent left] [label (text "Ajouter →" "Add →")] [callback (lambda (button event) (add-spots))])

    ;; at the right : the tabs
    {right <+ (new vertical-panel% [parent columns])}
    (new message% [parent right] [label (text "Onglets" "Tabs")])
    {tab-list <+ (new list-box% [parent right] [label #f] [choices '()] [style '(single)])}
    {tab-buttons <+ (new horizontal-panel% [parent right] [stretchable-height #f])}
    (new button% [parent tab-buttons] [label (text "Retirer" "Remove")] [callback (lambda (button event) (remove-tab))])
    (new button% [parent tab-buttons] [label (text "Monter" "Up")] [callback (lambda (button event) (move-tab -1))])
    (new button% [parent tab-buttons] [label (text "Descendre" "Down")] [callback (lambda (button event) (move-tab 1))])

    ;; at the bottom : Annuler and OK
    {bottom <+ (new horizontal-panel% [parent dialog] [alignment '(right center)] [stretchable-height #f])}
    (new button% [parent bottom] [label (text "Annuler" "Cancel")]
                 [callback (lambda (button event) (send dialog show #f))])
    (new button% [parent bottom] [label "OK"] [style '(border)]
                 [callback (lambda (button event)
                             {choice <+ (map (lambda (site) (cons site (hash-ref working site))) sites)}
                             (save-spots! choice)
                             (send dialog show #f)
                             (on-ok choice))])

    (fill-countries)
    (fill-tabs)
    (send dialog show #t))

  ) ; end module
