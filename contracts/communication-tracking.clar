;; Adventure Travel Communication Tracking Contract
;; Enables real-time communication and location tracking

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u400))
(define-constant ERR-INVALID-INPUT (err u401))
(define-constant ERR-EXPEDITION-NOT-FOUND (err u402))
(define-constant ERR-MESSAGE-NOT-FOUND (err u403))
(define-constant ERR-CONTACT-NOT-FOUND (err u404))
(define-constant ERR-LOCATION-NOT-FOUND (err u405))

;; Data Variables
(define-data-var expedition-counter uint u0)
(define-data-var message-counter uint u0)
(define-data-var location-counter uint u0)
(define-data-var contact-counter uint u0)

;; Expedition Communication Data Structure
(define-map expeditions
  { expedition-id: uint }
  {
    expedition-name: (string-ascii 100),
    guide-id: uint,
    participants: (string-ascii 500),
    start-date: uint,
    end-date: uint,
    status: (string-ascii 20),
    emergency-level: uint,
    last-contact: uint,
    created-by: principal,
    created-at: uint
  }
)

;; Communication Messages
(define-map communication-messages
  { message-id: uint }
  {
    expedition-id: uint,
    sender: principal,
    message-type: (string-ascii 20),
    message-content: (string-ascii 500),
    priority: uint,
    location-id: (optional uint),
    timestamp: uint,
    acknowledged: bool,
    emergency: bool
  }
)

;; Location Tracking
(define-map location-updates
  { location-id: uint }
  {
    expedition-id: uint,
    reporter: principal,
    latitude: (string-ascii 20),
    longitude: (string-ascii 20),
    altitude: uint,
    accuracy: uint,
    weather-conditions: (string-ascii 100),
    group-status: (string-ascii 50),
    timestamp: uint,
    verified: bool
  }
)

;; Emergency Contacts
(define-map emergency-contacts
  { contact-id: uint }
  {
    expedition-id: uint,
    contact-name: (string-ascii 100),
    contact-type: (string-ascii 30),
    phone-number: (string-ascii 20),
    email: (string-ascii 100),
    relationship: (string-ascii 50),
    priority: uint,
    active: bool
  }
)

;; Check-in Schedule
(define-map checkin-schedule
  { expedition-id: uint, scheduled-time: uint }
  {
    completed: bool,
    actual-time: (optional uint),
    status-report: (string-ascii 200),
    location-id: (optional uint)
  }
)

;; Private Functions

;; Validate priority level (1-5 scale)
(define-private (validate-priority (priority uint))
  (and (>= priority u1) (<= priority u5)))

;; Validate emergency level (0-3 scale)
(define-private (validate-emergency-level (level uint))
  (<= level u3))

;; Check if user is authorized for expedition
(define-private (is-authorized-for-expedition (expedition-id uint))
  (match (map-get? expeditions { expedition-id: expedition-id })
    expedition (or (is-eq tx-sender CONTRACT-OWNER)
                   (is-eq tx-sender (get created-by expedition)))
    false))

;; Check if expedition exists
(define-private (expedition-exists (expedition-id uint))
  (is-some (map-get? expeditions { expedition-id: expedition-id })))

;; Public Functions

;; Create new expedition communication setup
(define-public (create-expedition-communication
  (expedition-name (string-ascii 100))
  (guide-id uint)
  (participants (string-ascii 500))
  (start-date uint)
  (end-date uint))
  (let ((expedition-id (+ (var-get expedition-counter) u1)))
    (asserts! (> (len expedition-name) u0) ERR-INVALID-INPUT)
    (asserts! (> guide-id u0) ERR-INVALID-INPUT)
    (asserts! (> (len participants) u0) ERR-INVALID-INPUT)
    (asserts! (> end-date start-date) ERR-INVALID-INPUT)
    (asserts! (>= start-date block-height) ERR-INVALID-INPUT)

    (map-set expeditions
      { expedition-id: expedition-id }
      {
        expedition-name: expedition-name,
        guide-id: guide-id,
        participants: participants,
        start-date: start-date,
        end-date: end-date,
        status: "planned",
        emergency-level: u0,
        last-contact: block-height,
        created-by: tx-sender,
        created-at: block-height
      })

    (var-set expedition-counter expedition-id)
    (ok expedition-id)))

;; Send communication message
(define-public (send-message
  (expedition-id uint)
  (message-type (string-ascii 20))
  (message-content (string-ascii 500))
  (priority uint)
  (emergency bool))
  (let ((message-id (+ (var-get message-counter) u1))
        (expedition (unwrap! (map-get? expeditions { expedition-id: expedition-id }) ERR-EXPEDITION-NOT-FOUND)))
    (asserts! (is-authorized-for-expedition expedition-id) ERR-NOT-AUTHORIZED)
    (asserts! (validate-priority priority) ERR-INVALID-INPUT)
    (asserts! (> (len message-content) u0) ERR-INVALID-INPUT)
    (asserts! (> (len message-type) u0) ERR-INVALID-INPUT)

    (map-set communication-messages
      { message-id: message-id }
      {
        expedition-id: expedition-id,
        sender: tx-sender,
        message-type: message-type,
        message-content: message-content,
        priority: priority,
        location-id: none,
        timestamp: block-height,
        acknowledged: false,
        emergency: emergency
      })

    ;; Update expedition last contact and emergency level
    (map-set expeditions
      { expedition-id: expedition-id }
      (merge expedition {
        last-contact: block-height,
        emergency-level: (if emergency u3 (get emergency-level expedition))
      }))

    (var-set message-counter message-id)
    (ok message-id)))

;; Update location
(define-public (update-location
  (expedition-id uint)
  (latitude (string-ascii 20))
  (longitude (string-ascii 20))
  (altitude uint)
  (accuracy uint)
  (weather-conditions (string-ascii 100))
  (group-status (string-ascii 50)))
  (let ((location-id (+ (var-get location-counter) u1)))
    (asserts! (expedition-exists expedition-id) ERR-EXPEDITION-NOT-FOUND)
    (asserts! (is-authorized-for-expedition expedition-id) ERR-NOT-AUTHORIZED)
    (asserts! (> (len latitude) u0) ERR-INVALID-INPUT)
    (asserts! (> (len longitude) u0) ERR-INVALID-INPUT)
    (asserts! (> (len group-status) u0) ERR-INVALID-INPUT)

    (map-set location-updates
      { location-id: location-id }
      {
        expedition-id: expedition-id,
        reporter: tx-sender,
        latitude: latitude,
        longitude: longitude,
        altitude: altitude,
        accuracy: accuracy,
        weather-conditions: weather-conditions,
        group-status: group-status,
        timestamp: block-height,
        verified: false
      })

    ;; Update expedition last contact
    (let ((expedition (unwrap! (map-get? expeditions { expedition-id: expedition-id }) ERR-EXPEDITION-NOT-FOUND)))
      (map-set expeditions
        { expedition-id: expedition-id }
        (merge expedition { last-contact: block-height })))

    (var-set location-counter location-id)
    (ok location-id)))

;; Add emergency contact
(define-public (add-emergency-contact
  (expedition-id uint)
  (contact-name (string-ascii 100))
  (contact-type (string-ascii 30))
  (phone-number (string-ascii 20))
  (email (string-ascii 100))
  (relationship (string-ascii 50))
  (priority uint))
  (let ((contact-id (+ (var-get contact-counter) u1)))
    (asserts! (expedition-exists expedition-id) ERR-EXPEDITION-NOT-FOUND)
    (asserts! (is-authorized-for-expedition expedition-id) ERR-NOT-AUTHORIZED)
    (asserts! (validate-priority priority) ERR-INVALID-INPUT)
    (asserts! (> (len contact-name) u0) ERR-INVALID-INPUT)
    (asserts! (> (len phone-number) u0) ERR-INVALID-INPUT)

    (map-set emergency-contacts
      { contact-id: contact-id }
      {
        expedition-id: expedition-id,
        contact-name: contact-name,
        contact-type: contact-type,
        phone-number: phone-number,
        email: email,
        relationship: relationship,
        priority: priority,
        active: true
      })

    (var-set contact-counter contact-id)
    (ok contact-id)))

;; Schedule check-in
(define-public (schedule-checkin (expedition-id uint) (scheduled-time uint))
  (begin
    (asserts! (expedition-exists expedition-id) ERR-EXPEDITION-NOT-FOUND)
    (asserts! (is-authorized-for-expedition expedition-id) ERR-NOT-AUTHORIZED)
    (asserts! (> scheduled-time block-height) ERR-INVALID-INPUT)

    (map-set checkin-schedule
      { expedition-id: expedition-id, scheduled-time: scheduled-time }
      {
        completed: false,
        actual-time: none,
        status-report: "",
        location-id: none
      })
    (ok true)))

;; Complete check-in
(define-public (complete-checkin
  (expedition-id uint)
  (scheduled-time uint)
  (status-report (string-ascii 200))
  (location-id (optional uint)))
  (let ((checkin (unwrap! (map-get? checkin-schedule { expedition-id: expedition-id, scheduled-time: scheduled-time }) ERR-INVALID-INPUT)))
    (asserts! (is-authorized-for-expedition expedition-id) ERR-NOT-AUTHORIZED)
    (asserts! (not (get completed checkin)) ERR-INVALID-INPUT)

    (map-set checkin-schedule
      { expedition-id: expedition-id, scheduled-time: scheduled-time }
      (merge checkin {
        completed: true,
        actual-time: (some block-height),
        status-report: status-report,
        location-id: location-id
      }))
    (ok true)))

;; Acknowledge message
(define-public (acknowledge-message (message-id uint))
  (let ((message (unwrap! (map-get? communication-messages { message-id: message-id }) ERR-MESSAGE-NOT-FOUND)))
    (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                  (is-authorized-for-expedition (get expedition-id message))) ERR-NOT-AUTHORIZED)

    (map-set communication-messages
      { message-id: message-id }
      (merge message { acknowledged: true }))
    (ok true)))

;; Update expedition status
(define-public (update-expedition-status (expedition-id uint) (new-status (string-ascii 20)))
  (let ((expedition (unwrap! (map-get? expeditions { expedition-id: expedition-id }) ERR-EXPEDITION-NOT-FOUND)))
    (asserts! (is-authorized-for-expedition expedition-id) ERR-NOT-AUTHORIZED)
    (asserts! (> (len new-status) u0) ERR-INVALID-INPUT)

    (map-set expeditions
      { expedition-id: expedition-id }
      (merge expedition { status: new-status }))
    (ok true)))

;; Read-only Functions

;; Get expedition details
(define-read-only (get-expedition (expedition-id uint))
  (map-get? expeditions { expedition-id: expedition-id }))

;; Get message details
(define-read-only (get-message (message-id uint))
  (map-get? communication-messages { message-id: message-id }))

;; Get location update
(define-read-only (get-location-update (location-id uint))
  (map-get? location-updates { location-id: location-id }))

;; Get emergency contact
(define-read-only (get-emergency-contact (contact-id uint))
  (map-get? emergency-contacts { contact-id: contact-id }))

;; Get check-in status
(define-read-only (get-checkin-status (expedition-id uint) (scheduled-time uint))
  (map-get? checkin-schedule { expedition-id: expedition-id, scheduled-time: scheduled-time }))

;; Get current counters
(define-read-only (get-expedition-counter)
  (var-get expedition-counter))

(define-read-only (get-message-counter)
  (var-get message-counter))

(define-read-only (get-location-counter)
  (var-get location-counter))

(define-read-only (get-contact-counter)
  (var-get contact-counter))
