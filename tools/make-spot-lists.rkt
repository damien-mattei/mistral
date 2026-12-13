#lang reader SRFI-105

;; make-spot-lists.rkt : make the lists of the spots of Windguru and Winds-Up on the coast of the Mediterranean , by
;; country , for the window Config of Mistral : ../data/spots-windguru.rktd and ../data/spots-winds-up.rktd
;; run it by hand , from the directory tools : racket make-spot-lists.rkt
;;
;; the lists of the spots are asked once to each site , by its own page in a web view (as a visit) ; the sites do not
;; give the country of a spot : it is computed from its position , with the maps of Natural Earth (public domain) ,
;; downloaded once in cache/
;; a spot is kept if it is at most 15 km from the Mediterranean ; its country is the one that holds it , else the
;; nearest one

(module make-spot-lists racket/gui

  (require Scheme+)
  (require json)
  (require net/url)
  (require racket/runtime-path)
  (require "../webview.rkt")

  ;; the box of the Mediterranean : longitudes and latitudes in degrees
  {west <+ -7.0}
  {east <+ 38.0}
  {south <+ 29.0}
  {north <+ 47.5}

  ;; the distance of a spot to the sea , at most , in km
  {coast-distance <+ 15.0}

  ;; the seas of Natural Earth that are the Mediterranean (the Strait of Gibraltar for Tarifa)
  {mediterranean-seas <+ '("Mediterranean Sea" "Tyrrhenian Sea" "Golfe du Lion" "Adriatic Sea" "Ionian Sea"
                           "Balearic Sea" "Aegean Sea" "Gulf of Gabès" "Gulf of Sidra" "Sea of Crete"
                           "Ligurian Sea" "Alboran Sea" "Strait of Gibraltar")}

  ;; print , at once (the output can be a pipe)
  (define (say . arguments)
    (apply printf arguments)
    (flush-output))

  (define-runtime-path cache "cache")
  (define-runtime-path data "../data")

  {natural-earth <+ "https://raw.githubusercontent.com/nvkelso/natural-earth-vector/master/geojson/"}

  ;; the GeoJSON file of Natural Earth named name , downloaded in cache/ the first time
  (define (natural-earth-file name)
    {path <+ (build-path cache (string-append name ".geojson"))}
    (unless (file-exists? path)
      (make-directory* cache)
      (say "download of ~a\n" name)
      (call-with-output-file path
        (lambda (out)
          (copy-port (get-pure-port (string->url (string-append natural-earth name ".geojson")) #:redirections 5)
                     out))))
    (call-with-input-file path read-json))

  ;; the geometry : a ring is a vector of points (longitude . latitude) , a polygon a list of rings (the first is the
  ;; outline , the others the holes) , an area a list of polygons

  (define (ring coordinates)
    (list->vector (map (lambda (point) (cons (exact->inexact (first point)) (exact->inexact (second point))))
                       coordinates)))

  (define (geometry->area geometry)
    {coordinates <+ (hash-ref geometry 'coordinates)}
    (if (string=? (hash-ref geometry 'type) "Polygon")
        (list (map ring coordinates))
        (map (lambda (polygon) (map ring polygon)) coordinates)))

  ;; the bounds of an area : (west east south north)
  (define (area-bounds area)
    {points <+ (append-map (lambda (polygon) (vector->list (first polygon))) area)}
    (list (apply min (map car points)) (apply max (map car points))
          (apply min (map cdr points)) (apply max (map cdr points))))

  ;; is the point in the bounds , widened by margin degrees ?
  (define (near-bounds? bounds lon lat margin)
    (and {(first bounds) - margin <= lon} {lon <= (second bounds) + margin}
         {(third bounds) - margin <= lat} {lat <= (fourth bounds) + margin}))

  ;; is the point in the ring ? (a ray from the point to the east crosses the ring an odd number of times)
  (define (in-ring? lon lat ring)
    {n <+ (vector-length ring)}
    (let loop ((i 0) (j {n - 1}) (inside #f))
      (if {i = n}
          inside
          (let ((xi (car (vector-ref ring i))) (yi (cdr (vector-ref ring i)))
                (xj (car (vector-ref ring j))) (yj (cdr (vector-ref ring j))))
            (loop {i + 1} i
                  (if (and (not (eq? {yi > lat} {yj > lat}))
                           {lon < (xj - xi) * (lat - yi) / (yj - yi) + xi})
                      (not inside)
                      inside))))))

  (define (in-area? lon lat area)
    (ormap (lambda (polygon)
             (and (in-ring? lon lat (first polygon))
                  (not (ormap (lambda (hole) (in-ring? lon lat hole)) (rest polygon)))))
           area))

  ;; the distance in km from the point to the edges of the ring , on a plane tangent at the point
  {km-per-degree <+ 111.2}
  (define (ring-distance lon lat ring)
    {kx <+ km-per-degree * (cos (degrees->radians lat))}
    {n <+ (vector-length ring)}
    (let loop ((i 0) (best +inf.0))
      (if {i >= n - 1}
          best
          (let* ((ax {kx * ((car (vector-ref ring i)) - lon)}) (ay {km-per-degree * ((cdr (vector-ref ring i)) - lat)})
                 (bx {kx * ((car (vector-ref ring (+ i 1))) - lon)})
                 (by {km-per-degree * ((cdr (vector-ref ring (+ i 1))) - lat)})
                 (dx {bx - ax}) (dy {by - ay})
                 (length2 {dx * dx + dy * dy})
                 ;; the nearest point of the segment : a + t (b - a) , t in [0 , 1]
                 (t (if {length2 = 0.0} 0.0 (max 0.0 (min 1.0 {(0.0 - ax * dx - ay * dy) / length2}))))
                 (px {ax + t * dx}) (py {ay + t * dy}))
            (loop {i + 1} (min best (sqrt {px * px + py * py})))))))

  (define (area-distance lon lat area)
    (apply min (append-map (lambda (polygon) (map (lambda (ring) (ring-distance lon lat ring)) polygon)) area)))

  ;; the seas of the Mediterranean : a list of (area . bounds)
  (define (mediterranean)
    (filter-map (lambda (feature)
                  {properties <+ (hash-ref feature 'properties)}
                  (and (member (hash-ref properties 'name) mediterranean-seas)
                       ($+> {area <+ (geometry->area (hash-ref feature 'geometry))}
                            (cons area (area-bounds area)))))
                (hash-ref (natural-earth-file "ne_10m_geography_marine_polys") 'features)))

  ;; the countries near the Mediterranean : a list of (names area . bounds) , names = (English French)
  (define (countries)
    (filter-map (lambda (feature)
                  {properties <+ (hash-ref feature 'properties)}
                  {area <+ (geometry->area (hash-ref feature 'geometry))}
                  {bounds <+ (area-bounds area)}
                  (and {(first bounds) < east} {(second bounds) > west} {(third bounds) < north} {(fourth bounds) > south}
                       (cons (list (hash-ref properties 'NAME) (hash-ref properties 'NAME_FR)) (cons area bounds))))
                (hash-ref (natural-earth-file "ne_50m_admin_0_countries") 'features)))

  ;; is the spot at most coast-distance km from the sea ?
  (define (near-sea? lon lat seas)
    {margin <+ coast-distance / km-per-degree / (cos (degrees->radians lat))}
    (ormap (lambda (sea)
             (and (near-bounds? (cdr sea) lon lat margin)
                  (or (in-area? lon lat (car sea))
                      {(area-distance lon lat (car sea)) <= coast-distance})))
           seas))

  ;; the names of the country of the spot : the one that holds it , else the nearest one (at most 50 km) , else #f
  (define (country-of lon lat countries)
    {holder <+ (findf (lambda (country) (and (near-bounds? (cddr country) lon lat 0.0) (in-area? lon lat (cadr country))))
                      countries)}
    (if holder
        (car holder)
        ($+> {near <+ (filter (lambda (country) (near-bounds? (cddr country) lon lat 0.7)) countries)}
             {distances <+ (map (lambda (country) (cons (area-distance lon lat (cadr country)) (car country))) near)}
             {nearest <+ (and (pair? distances) (argmin car distances))}
             (and nearest {(car nearest) <= 50.0} (cdr nearest)))))

  ;; the spots of the Mediterranean , from the spots (id name lat lon) of a site : a list of (names (name id lat lon) ...)
  ;; sorted by the English name of the country and by the name of the spot
  (define (by-country spots seas countries)
    {table <+ (make-hash)}
    {seen <+ (make-hash)}
    (for-each (lambda (spot)
                {id <+ (first spot)}
                {name <+ (if (string? (second spot)) (string-trim (second spot)) "")} ; some names are null
                {lat <+ (exact->inexact (third spot))}
                {lon <+ (exact->inexact (fourth spot))}
                (when (and (not (string=? name "")) (not (hash-ref seen id #f))
                           {west <= lon} {lon <= east} {south <= lat} {lat <= north}
                           (near-sea? lon lat seas))
                  (hash-set! seen id #t)
                  {country <+ (country-of lon lat countries)}
                  (when country
                    (hash-update! table country (lambda (l) (cons (list name id lat lon) l)) '()))))
              spots)
    (sort (hash-map table (lambda (country spots)
                            (cons country (sort spots string-ci<? #:key first))))
          string<? #:key caar))

  ;; write the lists in data/file and print the number of spots of each country
  (define (save lists file site)
    (make-directory* data)
    (call-with-output-file (build-path data file) #:exists 'truncate
      (lambda (out)
        (fprintf out ";; the spots of ~a on the coast of the Mediterranean , by country : made by tools/make-spot-lists.rkt\n" site)
        (pretty-write lists out)))
    (say "~a : ~a spots\n" site (apply + (map (lambda (country) (length (cdr country))) lists)))
    (for-each (lambda (country) (say "  ~a : ~a\n" (first (car country)) (length (cdr country)))) lists))

  ;; the JavaScript that gives the list of the spots of a site , as JSON [[id , name , lat , lon] ...]
  ;; Windguru : its map of the spots asks the list (with a key) : the same request is made again
  {windguru-script <+ (string-append
                       "for (let i = 0; i < 60; i++) {"
                       " const request = performance.getEntriesByType('resource').map(e => e.name)"
                       ".find(n => /q=spots&opt=simplemap/.test(n));"
                       " if (request) { const r = await fetch(request); return JSON.stringify((await r.json()).spots); }"
                       " await new Promise(resolve => setTimeout(resolve, 500)); }"
                       " return null;")}
  ;; Winds-Up : the request of its map of the spots , for the box of the Mediterranean (its answer is read by eval)
  {winds-up-script <+ (format (string-append
                               "const r = await fetch('/v2/ajax.php', {method: 'POST',"
                               " headers: {'Content-Type': 'application/x-www-form-urlencoded'},"
                               " body: 'action=listSpotMap&nelat=~a&nelon=~a&swlat=~a&swlon=~a'});"
                               " const spots = Object.values(eval('(' + (await r.text()) + ')'));"
                               " return JSON.stringify(spots.map(s => [Number(s.id), s.title, Number(s.lat), Number(s.lon)]));")
                              north east south west)}

  (say "reading of the maps of Natural Earth\n")
  {seas <+ (mediterranean)}
  {country-list <+ (countries)}
  (say "~a seas , ~a countries\n" (length seas) (length country-list))

  {frame <+ (new frame% [label "make-spot-lists"] [width 900] [height 500])}
  {pages <+ (new horizontal-panel% [parent frame])}
  {waiting <+ 2}

  ;; load the page of a site , then run its script , then make and save its lists
  (define (spots-of-site url script file site)
    {page <+ (new web-panel% [parent pages] [url url])}
    (send page after-loading
          (lambda ()
            (send page call-javascript script
                  (lambda (text)
                    (if text
                        (save (by-country (string->jsexpr text) seas country-list) file site)
                        (say "~a : no answer\n" site))
                    {waiting <- waiting - 1}
                    (when {waiting = 0}
                      (exit 0)))))))

  (send frame show #t)
  (spots-of-site "https://www.windguru.cz/map/spot/" windguru-script "spots-windguru.rktd" "Windguru")
  (spots-of-site "https://fr.winds-up.com/carte" winds-up-script "spots-winds-up.rktd" "Winds-Up")

  ) ; end module
