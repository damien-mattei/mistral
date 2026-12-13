#lang reader SRFI-105

;; Mistral : an application that shows the map of the wind of Poseidon , and below it the forecasts of Windguru
;; for several spots , one in each tab , and at the right the live wind of Winds-Up for several spots , one in each tab
;; run it with : racket mistral.rkt

(module mistral racket/gui

  (require Scheme+)
  (require "webview.rkt")
  (require "config.rkt")

  ;; the language of the system , from the first variable set among LANGUAGE , LC_ALL , LC_MESSAGES and LANG :
  ;; fr_FR.UTF-8 gives "fr" ; English when none gives a language (C , POSIX)
  (define (system-language)
    {codes <+ (filter-map (lambda (variable)
                            {value <+ (getenv variable)}
                            {code <+ (and value (regexp-match #rx"^([a-z][a-z])" value))}
                            (and code (second code)))
                          '("LANGUAGE" "LC_ALL" "LC_MESSAGES" "LANG"))}
    (if (null? codes)
        "en"
        (first codes)))

  {language <+ (system-language)}

  ;; the sites are asked in the language of the system , else in English
  (set-preferred-languages! (remove-duplicates (list language "en")))

  ;; today , at noon UTC , as written in the URL of Poseidon : 2026-12-12T12:00:00Z
  (define (today-at-noon-utc)
    {d <+ (seconds->date (current-seconds) #f)} ; #f : the date in UTC
    (define (two-digits n) (~r n #:min-width 2 #:pad-string "0"))
    (string-append (number->string (date-year d)) "-" (two-digits (date-month d)) "-" (two-digits (date-day d))
                   "T12:00:00Z"))

  ;; a map of the forecast of Poseidon (HCMR , Greece) : param is the field shown , w10 the wind at 10 m
  ;; Poseidon is in English (/map) and in Greek (/el/map)
  (define (poseidon-url param)
    {page <+ (if (string=? language "el") "el/map" "map")}
    (string-append "https://poseidon.hcmr.gr/" page "?model=meteo&param=" param
                   "&date=" (today-at-noon-utc)
                   "&coords=38,24,5")) ; latitude , longitude , zoom

  ;; the forecast of a spot of Windguru , by its number : only the table of the model WG (m=100) ,
  ;; with the widget of Windguru (wind and gusts in knots , temperature in °C , 240 hours , in the language of the system)
  ;; the lines : wind , gusts , direction , temperature , clouds , precipitation , rating
  (define (windguru-url spot)
    {s <+ (number->string spot)}
    (string-append "https://www.windguru.cz/widget-fcst-iframe.php?s=" s "&m=100&lng=" language
                   "&uid=wg_fwdg_" s "&wj=knots&tj=c&odh=0&doh=24&fhours=240&vt=forecasts"
                   "&p=WINDSPD,GUST,SMER,TMP,CDC,APCPs,RATING"))

  ;; the live wind of a spot of Winds-Up , by its number ; the page adapts to the narrow column
  ;; the language of Winds-Up is the one of its address : fr.winds-up.com or en.winds-up.com
  ;; the map of the jellyfish seen in the last 24 hours , of Meduseo , in the language of the system if the site has it
  (define (meduseo-url)
    {site-language <+ (if (member language '("fr" "en" "es" "it" "nl" "de")) language "en")}
    (string-append "https://meduseo.com/" site-language "/"))

  ;; the map of Meduseo is a local variable of its script : the script below takes it through Leaflet , by replacing
  ;; for a moment the method invalidateSize of all the maps , that the map calls when the window changes size ; then it
  ;; centers the map on Giens , with the zoom that shows from Marseille to Nice
  {center-jellyfish-map <+ (string-append
                            "if (window.L && L.Map && ! window.mistralCentered) {"
                            " if (! window.mistralPatched) { window.mistralPatched = true;"
                            " var original = L.Map.prototype.invalidateSize;"
                            " L.Map.prototype.invalidateSize = function (options) {"
                            " if (! window.mistralCentered && this.getContainer().id == 'map') {"
                            " window.mistralCentered = true; L.Map.prototype.invalidateSize = original; var m = this;"
                            " setTimeout(function () {"
                            " m.setView([43.3, 6.13], m.getBoundsZoom([[42.9, 4.95], [43.75, 7.35]])); }, 0); }"
                            " return original.call(this, options); }; }"
                            " window.dispatchEvent(new Event('resize')); }")}

  ;; the page of Winds-Up at path : spot/2 , carte ...
  (define (winds-up-page path)
    {site <+ (if (string=? language "fr") "fr" "en")}
    (string-append "https://" site ".winds-up.com/" path))

  (define (winds-up-url spot)
    (winds-up-page (string-append "spot/" (number->string spot))))

  ;; the map of the spots of Winds-Up (Leaflet , in the variable map of the page) opens where it was left :
  ;; the script centers it on the peninsula of Giens , once
  {center-on-giens <+ (string-append "if (window.map && map.setView && ! window.mistralCentered) {"
                                     " window.mistralCentered = true; map.setView([43.05, 6.13], 11); }")}

  ;; the forecasts of the wind for the region Provence-Alpes-Côte d'Azur : the maps of La Chaîne Météo and Météo-France , and the coastal
  ;; bulletins of Météo-France ; in a narrow column the sites show their version for the mobile phones
  ;; a page is : the title of its tab , its URL , and maybe a script run after its loading (see web-panel%)
  ;; the maps of La Chaîne Météo and Météo-France show the weather : this script chooses their view of the wind ,
  ;; the control whose text is label : a button or a link is clicked , an option of a menu (select) is chosen ;
  ;; the main menu of the site is left out ; once only ; block : where the control is put in the window by the
  ;; scrolling , 'start' (at the top) or 'end' (at the bottom) ; opener : the CSS selector of the button of a menu ,
  ;; whose items are made only when it opens : if the control is not there , the script opens the menu , and the next
  ;; run of the script (see web-panel%) finds the control
  (define (choose-script label block [opener #f])
    (string-append "if (! window.mistralChosen) {"
                   " var found = Array.from(document.querySelectorAll('a, button, li, option, [role=option], [role=tab]'))"
                   ".filter(e => e.textContent.trim() == '" label "' && ! e.closest('[class*=main_menu]'));"
                   ;; the innermost : a li that holds only the button has the same text , and comes before it
                   " var c = found.find(e => ! found.some(o => o != e && e.contains(o)));"
                   " if (c) { window.mistralChosen = true;"
                   " if (c.tagName == 'OPTION') { c.selected = true;"
                   " c.parentElement.dispatchEvent(new Event('change', {bubbles: true})); }"
                   " else c.click();"
                   " (c.tagName == 'OPTION' ? c.parentElement : c).scrollIntoView({block: '" block "'}); }"
                   (if opener
                       (string-append " else { var o = document.querySelector('" opener "'); if (o) o.click(); }")
                       "")
                   " }"))

  {region-pages <+ (list (list "La Chaîne Météo"
                               "https://www.lachainemeteo.com/meteo-france/region-26/previsions-meteo-provence-alpes-cote-d-azur-aujourdhui"
                               (choose-script "Vents" "end"))
                         (list "Météo-France"
                               "https://meteofrance.com/previsions-meteo-france/provence-alpes-cote-d-azur/12"
                               (choose-script "Vent" "start" ".mf-weather-picker-toggle"))
                         (list "Côte Camargue - St Raphaël"
                               "https://meteofrance.com/meteo-marine/port-camargue-saint-raphael/BMSCOTE-02-02")
                         (list "Côte St Raphaël - Menton"
                               "https://meteofrance.com/meteo-marine/saint-raphael-menton/BMSCOTE-02-03"))}

  ;; the pages of the tabs of Windguru and Winds-Up (title URL [script]) , from the chosen spots (see config.rkt) ;
  ;; the tab Carte of Winds-Up is always the first one
  (define (windguru-pages choice)
    (map (lambda (spot) (list (first spot) (windguru-url (second spot))))
         (spots-of choice 'windguru)))

  (define (winds-up-pages choice)
    (cons (list (if (string=? language "fr") "Carte" "Map") (winds-up-page "carte") center-on-giens)
          (map (lambda (spot) (list (first spot) (winds-up-url (second spot))))
               (spots-of choice 'winds-up))))

  {choice <+ (read-spots)}

  ;; the new choice of the window Config : the tabs of a site are made again if its spots changed
  (define (change-spots new-choice)
    (unless (equal? (spots-of new-choice 'windguru) (spots-of choice 'windguru))
      (send windguru-tabs set-pages (windguru-pages new-choice)))
    (unless (equal? (spots-of new-choice 'winds-up) (spots-of choice 'winds-up))
      (send winds-up-tabs set-pages (winds-up-pages new-choice)))
    {choice <- new-choice})

  ;; a panel of tabs , one for each page (title , URL) : the page of a tab is loaded the first time the tab is shown ,
  ;; so that at the start only the first page of each panel of tabs is loaded
  ;; pages in tabs , one page of pages (title url [script]) in each tab ; beside : a procedure that puts other widgets
  ;; in the row of the tabs , next to them (the row is its argument) ; start : the number of the tab shown first
  ;; without beside , the pages are in the tab panel ; with beside , the tabs alone (a tab panel without border and
  ;; without children) are in a row , and the page shown is below them : a tab panel of racket/gui can not hold a
  ;; widget in the row of its tabs (and without children , GTK spreads its tabs , without the arrows : only for a few
  ;; tabs)
  (define (new-tab-panel parent pages
                         #:min-width [min-width 0] #:min-height [min-height 0]
                         #:stretchable-width [stretchable-width #t] #:stretchable-height [stretchable-height #t]
                         #:start [start 0] #:beside [beside #f])

    ;; show the page number i , the others are taken out of the panel of the pages
    (define (show i)
      {page <+ {panels[i]}}
      (send content change-children (lambda (children) (list page)))
      (send page load-once))

    ;; the web panels of the pages , loaded when they are shown the first time
    (define (make-panels pages)
      (list->vector (map (lambda (page)
                           (new web-panel% [parent content] [url (second page)] [lazy #t]
                                [script (and {(length page) = 3} (third page))]))
                         pages)))

    ;; the whole , with methods to show the page number i , to load it without showing it , and to change the pages
    {box <+ (new (class vertical-panel%
                   (super-new)
                   (define/public (select i)
                     (send tabs set-selection i)
                     (show i))
                   (define/public (load i)
                     (send {panels[i]} load-once))
                   ;; call proc when the page number i is loaded the first time
                   (define/public (after-loading i proc)
                     (send {panels[i]} after-loading proc))
                   ;; replace the pages : the old ones are closed (their web views destroyed) , the first new one is shown
                   (define/public (set-pages new-pages)
                     (send content change-children (lambda (children) '()))
                     (for-each (lambda (panel) (send panel close)) (vector->list panels))
                     (send tabs set (map first new-pages))
                     {panels <- (make-panels new-pages)}
                     (select 0)))
                 [parent parent]
                 [min-width min-width]
                 [min-height min-height]
                 [stretchable-width stretchable-width]
                 [stretchable-height stretchable-height])}

    {row <+ (if beside
                (new horizontal-panel% [parent box] [stretchable-height #f])
                box)}

    {tabs <+ (new tab-panel% [parent row]
                             [choices (map first pages)]
                             [style (if beside '(no-border) '())]
                             [stretchable-height (not beside)]
                             [callback (lambda (tab-panel event)
                                         (show (send tab-panel get-selection)))])}

    (when beside
      (beside row))

    {content <+ (if beside
                    (new panel% [parent box])
                    tabs)}

    {panels <+ (make-panels pages)}

    (send box select start)
    box)

  ;; the sizes of the children of a panel along an axis , for a total size : proportional to the weights ;
  ;; a child that would be smaller than its minimum gets its minimum , and the others share the rest
  (define (share total minima weights)
    (let loop ((clamped (map (lambda (m) #f) minima)))
      {free <+ total - (apply + (map (lambda (m c) (if c m 0)) minima clamped))}
      {free-weight <+ (apply + (map (lambda (w c) (if c 0 w)) weights clamped))}
      {sizes <+ (map (lambda (m w c) (if (or c (zero? free-weight)) m {free * w / free-weight}))
                     minima weights clamped)}
      {new-clamped <+ (map (lambda (s m c) (or c {s < m})) sizes minima clamped)}
      (if (equal? new-clamped clamped)
          sizes
          (loop new-clamped))))

  ;; a panel that shares its size between its children in proportion to weights (one for each child) , along the
  ;; direction horizontal or vertical : when the window grows , each child grows in the same proportion ;
  ;; the panels of racket/gui give all the place left to the stretchable children
  (define proportional-panel%
    (class panel%
      (init-field weights [direction 'horizontal])
      (super-new)

      {horizontal? <+ (eq? direction 'horizontal)}

      ;; info : for each child , its minimal width , its minimal height , and if it is stretchable in width and height
      (define/override (container-size info)
        {widths <+ (map first info)}
        {heights <+ (map second info)}
        (if horizontal?
            (values (apply + widths) (apply max 0 heights))
            (values (apply max 0 widths) (apply + heights))))

      (define/override (place-children info width height)
        {minima <+ (map (if horizontal? first second) info)}
        {sizes <+ (share (if horizontal? width height) minima weights)}
        ;; the children start at the integer part of the sums of the sizes before them
        {ends <+ (cdr (reverse (foldl (lambda (size sums) (cons {size + (car sums)} sums)) '(0) sizes)))}
        {starts <+ (cons 0 (map floor ends))}
        (map (lambda (start end)
               {size <+ (floor end) - start}
               (if horizontal?
                   (list start 0 size height)
                   (list 0 start width size)))
             (take starts (length sizes))
             ends))))

  {frame <+ (new frame% [label "Mistral"] [width 1650] [height 1000])}

  ;; at the left : the map and the tabs of the spots of Windguru ;
  ;; at the right : the tabs of the spots of Winds-Up and below the tabs of the forecasts of the region
  ;; the columns keep the proportion of their widths at the start (1200 and 450 pixels) when the window changes size
  {columns <+ (new proportional-panel% [parent frame] [weights '(1200 450)])}
  {left <+ (new vertical-panel% [parent columns])}

  ;; the map of the wind of Poseidon , or the map of the jellyfish , in tabs ; they take the height left by the tabs
  ;; of Windguru
  {maps <+ (new-tab-panel left (list (list "Poseidon" (poseidon-url "w10"))
                                     (list (if (string=? language "fr") "Méduses" "Jellyfish") (meduseo-url) center-jellyfish-map))
                               #:start 1
                               ;; a button to quit the application , at the right of the tabs
                               #:beside (lambda (row)
                                          ;; the window to choose the spots of the tabs of Windguru and Winds-Up
                                          (new button% [parent row]
                                                       [label "Config"]
                                                       [callback (lambda (button event)
                                                                   (open-config-window frame language change-spots))])
                                          (new button% [parent row]
                                                       [label (if (string=? language "fr") "Quitter" "Quit")]
                                                       [callback (lambda (button event) (exit 0))])))}

  ;; at the start the jellyfish are shown , while the map of Poseidon loads , then the map of Poseidon : 4 seconds after
  ;; the loading of the page of the jellyfish (its map is centered about 2 seconds after the loading)
  (send maps load 0)
  (send maps after-loading 1
        (lambda ()
          (new timer% [interval 4000] [just-once? #t] [notify-callback (lambda () (send maps select 0))])))

  ;; the height of the tabs of Windguru : the table WG (about 310 pixels) and the row of the tabs
  {windguru-tabs <+ (new-tab-panel left (windguru-pages choice) #:min-height 350 #:stretchable-height #f)}

  ;; the pages of the column at the right adapt to its width : at least 450 pixels
  {right <+ (new vertical-panel% [parent columns] [min-width 450])}

  {winds-up-tabs <+ (new-tab-panel right (winds-up-pages choice))}

  {region-tabs <+ (new-tab-panel right region-pages)}

  (send frame show #t)

  ) ; end module
