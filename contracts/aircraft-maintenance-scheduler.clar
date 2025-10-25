;; Aircraft Maintenance Scheduler Smart Contract
;; Tracks maintenance schedules across fleet, coordinates with MRO facilities,
;; manages spare parts, processes payments, and ensures compliance

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-unauthorized (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-no-capacity (err u105))
(define-constant err-parts-unavailable (err u106))
(define-constant err-invalid-status (err u107))

;; Data Variables
(define-data-var airline-count uint u0)
(define-data-var mro-count uint u0)
(define-data-var aircraft-count uint u0)
(define-data-var maintenance-count uint u0)
(define-data-var parts-supplier-count uint u0)
(define-data-var total-payments-processed uint u0)

;; Data Maps
(define-map airlines
  principal
  {
    name: (string-ascii 100),
    registered-at: uint,
    aircraft-count: uint,
    maintenance-completed: uint,
    total-spent: uint,
    active: bool
  }
)

(define-map mro-facilities
  principal
  {
    name: (string-ascii 100),
    location: (string-ascii 100),
    capacity: uint,
    available-slots: uint,
    registered-at: uint,
    maintenance-completed: uint,
    rating: uint,
    total-revenue: uint,
    active: bool
  }
)

(define-map aircraft
  (string-ascii 50) ;; aircraft-id
  {
    airline: principal,
    model: (string-ascii 50),
    last-maintenance: uint,
    next-maintenance: uint,
    hours-flown: uint,
    status: (string-ascii 20),
    compliance-verified: bool
  }
)

(define-map maintenance-schedules
  uint ;; schedule-id
  {
    aircraft-id: (string-ascii 50),
    airline: principal,
    mro-facility: principal,
    scheduled-date: uint,
    estimated-duration: uint,
    estimated-cost: uint,
    actual-cost: uint,
    status: (string-ascii 20),
    parts-reserved: bool,
    payment-processed: bool
  }
)

(define-map parts-suppliers
  principal
  {
    name: (string-ascii 100),
    registered-at: uint,
    parts-supplied: uint,
    total-revenue: uint,
    rating: uint,
    active: bool
  }
)

(define-map parts-inventory
  { supplier: principal, part-number: (string-ascii 50) }
  {
    part-name: (string-ascii 100),
    quantity-available: uint,
    unit-price: uint,
    last-updated: uint
  }
)

(define-map parts-reservations
  { schedule-id: uint, part-number: (string-ascii 50) }
  {
    supplier: principal,
    quantity-reserved: uint,
    reservation-date: uint,
    delivered: bool
  }
)

(define-map compliance-records
  { aircraft-id: (string-ascii 50), record-id: uint }
  {
    maintenance-type: (string-ascii 50),
    completion-date: uint,
    verified-by: principal,
    next-due-date: uint,
    certification-number: (string-ascii 50)
  }
)

(define-map compliance-record-count
  (string-ascii 50) ;; aircraft-id
  uint
)

;; Read-only functions
(define-read-only (get-airline (airline-addr principal))
  (map-get? airlines airline-addr)
)

(define-read-only (get-mro-facility (mro-addr principal))
  (map-get? mro-facilities mro-addr)
)

(define-read-only (get-aircraft (aircraft-id (string-ascii 50)))
  (map-get? aircraft aircraft-id)
)

(define-read-only (get-maintenance-schedule (schedule-id uint))
  (map-get? maintenance-schedules schedule-id)
)

(define-read-only (get-parts-supplier (supplier-addr principal))
  (map-get? parts-suppliers supplier-addr)
)

(define-read-only (get-parts-inventory (supplier principal) (part-number (string-ascii 50)))
  (map-get? parts-inventory { supplier: supplier, part-number: part-number })
)

(define-read-only (get-parts-reservation (schedule-id uint) (part-number (string-ascii 50)))
  (map-get? parts-reservations { schedule-id: schedule-id, part-number: part-number })
)

(define-read-only (get-compliance-record (aircraft-id (string-ascii 50)) (record-id uint))
  (map-get? compliance-records { aircraft-id: aircraft-id, record-id: record-id })
)

(define-read-only (get-compliance-count (aircraft-id (string-ascii 50)))
  (default-to u0 (map-get? compliance-record-count aircraft-id))
)

(define-read-only (get-statistics)
  (ok {
    airlines: (var-get airline-count),
    mros: (var-get mro-count),
    aircraft: (var-get aircraft-count),
    maintenance: (var-get maintenance-count),
    suppliers: (var-get parts-supplier-count),
    payments: (var-get total-payments-processed)
  })
)

;; Public functions
(define-public (register-airline (name (string-ascii 100)))
  (let
    (
      (airline-addr tx-sender)
    )
    (asserts! (is-none (map-get? airlines airline-addr)) err-already-exists)
    (map-set airlines airline-addr
      {
        name: name,
        registered-at: block-height,
        aircraft-count: u0,
        maintenance-completed: u0,
        total-spent: u0,
        active: true
      }
    )
    (var-set airline-count (+ (var-get airline-count) u1))
    (ok true)
  )
)

(define-public (register-mro-facility
  (name (string-ascii 100))
  (location (string-ascii 100))
  (capacity uint)
  )
  (let
    (
      (mro-addr tx-sender)
    )
    (asserts! (is-none (map-get? mro-facilities mro-addr)) err-already-exists)
    (map-set mro-facilities mro-addr
      {
        name: name,
        location: location,
        capacity: capacity,
        available-slots: capacity,
        registered-at: block-height,
        maintenance-completed: u0,
        rating: u100,
        total-revenue: u0,
        active: true
      }
    )
    (var-set mro-count (+ (var-get mro-count) u1))
    (ok true)
  )
)

(define-public (register-aircraft
  (aircraft-id (string-ascii 50))
  (model (string-ascii 50))
  (last-maintenance uint)
  (next-maintenance uint)
  )
  (let
    (
      (airline-addr tx-sender)
      (airline-data (unwrap! (map-get? airlines airline-addr) err-unauthorized))
    )
    (asserts! (is-none (map-get? aircraft aircraft-id)) err-already-exists)
    (asserts! (get active airline-data) err-unauthorized)
    
    (map-set aircraft aircraft-id
      {
        airline: airline-addr,
        model: model,
        last-maintenance: last-maintenance,
        next-maintenance: next-maintenance,
        hours-flown: u0,
        status: "active",
        compliance-verified: false
      }
    )
    
    (map-set airlines airline-addr
      (merge airline-data
        { aircraft-count: (+ (get aircraft-count airline-data) u1) }
      )
    )
    
    (var-set aircraft-count (+ (var-get aircraft-count) u1))
    (ok true)
  )
)

(define-public (schedule-maintenance
  (aircraft-id (string-ascii 50))
  (mro-facility principal)
  (scheduled-date uint)
  (estimated-duration uint)
  (estimated-cost uint)
  )
  (let
    (
      (airline-addr tx-sender)
      (aircraft-data (unwrap! (map-get? aircraft aircraft-id) err-not-found))
      (mro-data (unwrap! (map-get? mro-facilities mro-facility) err-not-found))
      (schedule-id (+ (var-get maintenance-count) u1))
    )
    (asserts! (is-eq (get airline aircraft-data) airline-addr) err-unauthorized)
    (asserts! (> (get available-slots mro-data) u0) err-no-capacity)
    (asserts! (get active mro-data) err-unauthorized)
    
    (map-set maintenance-schedules schedule-id
      {
        aircraft-id: aircraft-id,
        airline: airline-addr,
        mro-facility: mro-facility,
        scheduled-date: scheduled-date,
        estimated-duration: estimated-duration,
        estimated-cost: estimated-cost,
        actual-cost: u0,
        status: "scheduled",
        parts-reserved: false,
        payment-processed: false
      }
    )
    
    (map-set mro-facilities mro-facility
      (merge mro-data
        { available-slots: (- (get available-slots mro-data) u1) }
      )
    )
    
    (map-set aircraft aircraft-id
      (merge aircraft-data { status: "maint-scheduled" })
    )
    
    (var-set maintenance-count schedule-id)
    (ok schedule-id)
  )
)

(define-public (register-parts-supplier (name (string-ascii 100)))
  (let
    (
      (supplier-addr tx-sender)
    )
    (asserts! (is-none (map-get? parts-suppliers supplier-addr)) err-already-exists)
    (map-set parts-suppliers supplier-addr
      {
        name: name,
        registered-at: block-height,
        parts-supplied: u0,
        total-revenue: u0,
        rating: u100,
        active: true
      }
    )
    (var-set parts-supplier-count (+ (var-get parts-supplier-count) u1))
    (ok true)
  )
)

(define-public (update-parts-inventory
  (part-number (string-ascii 50))
  (part-name (string-ascii 100))
  (quantity uint)
  (unit-price uint)
  )
  (let
    (
      (supplier-addr tx-sender)
    )
    (asserts! (is-some (map-get? parts-suppliers supplier-addr)) err-unauthorized)
    (asserts! (> quantity u0) err-invalid-amount)
    (asserts! (> unit-price u0) err-invalid-amount)
    
    (map-set parts-inventory
      { supplier: supplier-addr, part-number: part-number }
      {
        part-name: part-name,
        quantity-available: quantity,
        unit-price: unit-price,
        last-updated: block-height
      }
    )
    (ok true)
  )
)

(define-public (reserve-parts
  (schedule-id uint)
  (part-number (string-ascii 50))
  (quantity uint)
  (supplier principal)
  )
  (let
    (
      (schedule-data (unwrap! (map-get? maintenance-schedules schedule-id) err-not-found))
      (parts-data (unwrap! (map-get? parts-inventory { supplier: supplier, part-number: part-number }) err-not-found))
    )
    (asserts! (is-eq (get airline schedule-data) tx-sender) err-unauthorized)
    (asserts! (>= (get quantity-available parts-data) quantity) err-parts-unavailable)
    
    (map-set parts-reservations
      { schedule-id: schedule-id, part-number: part-number }
      {
        supplier: supplier,
        quantity-reserved: quantity,
        reservation-date: block-height,
        delivered: false
      }
    )
    
    (map-set parts-inventory
      { supplier: supplier, part-number: part-number }
      (merge parts-data
        { quantity-available: (- (get quantity-available parts-data) quantity) }
      )
    )
    
    (map-set maintenance-schedules schedule-id
      (merge schedule-data { parts-reserved: true })
    )
    
    (ok true)
  )
)

(define-public (complete-maintenance (schedule-id uint) (actual-cost uint))
  (let
    (
      (schedule-data (unwrap! (map-get? maintenance-schedules schedule-id) err-not-found))
      (mro-data (unwrap! (map-get? mro-facilities (get mro-facility schedule-data)) err-not-found))
      (aircraft-data (unwrap! (map-get? aircraft (get aircraft-id schedule-data)) err-not-found))
    )
    (asserts! (is-eq (get mro-facility schedule-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status schedule-data) "scheduled") err-invalid-status)
    
    (map-set maintenance-schedules schedule-id
      (merge schedule-data
        {
          status: "completed",
          actual-cost: actual-cost
        }
      )
    )
    
    (map-set aircraft (get aircraft-id schedule-data)
      (merge aircraft-data
        {
          status: "active",
          last-maintenance: block-height,
          next-maintenance: (+ block-height u10000)
        }
      )
    )
    
    (map-set mro-facilities (get mro-facility schedule-data)
      (merge mro-data
        {
          available-slots: (+ (get available-slots mro-data) u1),
          maintenance-completed: (+ (get maintenance-completed mro-data) u1)
        }
      )
    )
    
    (ok true)
  )
)

(define-public (process-payment (schedule-id uint))
  (let
    (
      (schedule-data (unwrap! (map-get? maintenance-schedules schedule-id) err-not-found))
      (airline-data (unwrap! (map-get? airlines (get airline schedule-data)) err-not-found))
      (mro-data (unwrap! (map-get? mro-facilities (get mro-facility schedule-data)) err-not-found))
    )
    (asserts! (is-eq (get airline schedule-data) tx-sender) err-unauthorized)
    (asserts! (is-eq (get status schedule-data) "completed") err-invalid-status)
    (asserts! (not (get payment-processed schedule-data)) err-invalid-status)
    
    (map-set maintenance-schedules schedule-id
      (merge schedule-data { payment-processed: true })
    )
    
    (map-set airlines (get airline schedule-data)
      (merge airline-data
        {
          maintenance-completed: (+ (get maintenance-completed airline-data) u1),
          total-spent: (+ (get total-spent airline-data) (get actual-cost schedule-data))
        }
      )
    )
    
    (map-set mro-facilities (get mro-facility schedule-data)
      (merge mro-data
        { total-revenue: (+ (get total-revenue mro-data) (get actual-cost schedule-data)) }
      )
    )
    
    (var-set total-payments-processed (+ (var-get total-payments-processed) u1))
    (ok true)
  )
)

(define-public (update-compliance
  (aircraft-id (string-ascii 50))
  (maintenance-type (string-ascii 50))
  (next-due-date uint)
  (certification-number (string-ascii 50))
  )
  (let
    (
      (aircraft-data (unwrap! (map-get? aircraft aircraft-id) err-not-found))
      (record-count (get-compliance-count aircraft-id))
      (new-record-id (+ record-count u1))
    )
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    
    (map-set compliance-records
      { aircraft-id: aircraft-id, record-id: new-record-id }
      {
        maintenance-type: maintenance-type,
        completion-date: block-height,
        verified-by: tx-sender,
        next-due-date: next-due-date,
        certification-number: certification-number
      }
    )
    
    (map-set compliance-record-count aircraft-id new-record-id)
    
    (map-set aircraft aircraft-id
      (merge aircraft-data { compliance-verified: true })
    )
    
    (ok new-record-id)
  )
)

(define-public (update-mro-rating (mro-addr principal) (new-rating uint))
  (let
    (
      (mro-data (unwrap! (map-get? mro-facilities mro-addr) err-not-found))
    )
    (asserts! (is-eq contract-owner tx-sender) err-owner-only)
    (asserts! (<= new-rating u100) err-invalid-amount)
    
    (map-set mro-facilities mro-addr
      (merge mro-data { rating: new-rating })
    )
    (ok true)
  )
)

(define-public (update-aircraft-status (aircraft-id (string-ascii 50)) (new-status (string-ascii 20)))
  (let
    (
      (aircraft-data (unwrap! (map-get? aircraft aircraft-id) err-not-found))
    )
    (asserts! (is-eq (get airline aircraft-data) tx-sender) err-unauthorized)
    
    (map-set aircraft aircraft-id
      (merge aircraft-data { status: new-status })
    )
    (ok true)
  )
)

