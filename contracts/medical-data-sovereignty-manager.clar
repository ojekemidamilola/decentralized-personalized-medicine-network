;; Medical Data Sovereignty Manager Smart Contract
;; Manages patient medical data ownership and sharing
;; Enables selective health data disclosure and calculates data monetization

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_DATA_NOT_FOUND (err u201))
(define-constant ERR_INVALID_CONSENT (err u202))
(define-constant ERR_EXPIRED_CONSENT (err u203))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u204))
(define-constant ERR_ALREADY_REVOKED (err u205))
(define-constant ERR_INVALID_PARAMETERS (err u206))

;; Data Variables
(define-data-var next-data-id uint u1)
(define-data-var next-consent-id uint u1)
(define-data-var next-request-id uint u1)
(define-data-var total-data-records uint u0)
(define-data-var platform-fee-percentage uint u5) ;; 5% platform fee

;; Data Maps

;; Patient medical data registry
(define-map medical-data-records 
  { data-id: uint }
  {
    patient-address: principal,
    data-type: (string-ascii 50),
    data-hash: (string-ascii 64), ;; SHA-256 hash of encrypted data
    metadata: (string-ascii 300),
    sensitivity-level: uint, ;; 1-5 scale
    monetization-rate: uint, ;; STX per access
    created-block: uint,
    last-updated: uint,
    active: bool,
    access-count: uint
  }
)

;; Data sharing consent management
(define-map data-consents 
  { consent-id: uint }
  {
    patient-address: principal,
    data-id: uint,
    requester-address: principal,
    purpose: (string-ascii 200),
    consent-type: (string-ascii 30), ;; "one-time", "ongoing", "research"
    granted-block: uint,
    expiry-block: uint,
    revoked: bool,
    compensation-amount: uint,
    terms: (string-ascii 400)
  }
)

;; Data access requests
(define-map access-requests 
  { request-id: uint }
  {
    requester-address: principal,
    patient-address: principal,
    data-id: uint,
    purpose: (string-ascii 200),
    offered-compensation: uint,
    requested-block: uint,
    status: (string-ascii 20), ;; "pending", "approved", "denied", "expired"
    response-block: uint,
    access-duration: uint
  }
)

;; Data monetization tracking
(define-map monetization-records 
  { patient-address: principal, data-id: uint }
  {
    total-earned: uint,
    access-count: uint,
    last-access-block: uint,
    average-rate: uint,
    total-requests: uint,
    approved-requests: uint
  }
)

;; Patient data sovereignty profiles
(define-map sovereignty-profiles 
  { patient-address: principal }
  {
    default-consent-duration: uint,
    minimum-compensation: uint,
    auto-approve-research: bool,
    restricted-entities: (list 10 principal),
    preferred-compensation-token: (string-ascii 20),
    privacy-level: uint, ;; 1-5 scale
    total-data-records: uint,
    total-earnings: uint
  }
)

;; Data usage tracking
(define-map data-usage-logs 
  { data-id: uint, accessor-address: principal, access-block: uint }
  {
    purpose: (string-ascii 200),
    compensation-paid: uint,
    consent-id: uint,
    usage-duration: uint,
    data-portions-accessed: (string-ascii 100)
  }
)

;; Patient address to data IDs mapping
(define-map patient-data-registry 
  { patient-address: principal }
  { data-ids: (list 50 uint) }
)

;; Private Functions

;; Validate consent parameters
(define-private (is-valid-consent-duration (duration uint))
  (and (> duration u0) (<= duration u52560)) ;; Max 1 year in blocks (~10 min blocks)
)

;; Calculate compensation after platform fee
(define-private (calculate-net-compensation (gross-amount uint))
  (let ((platform-fee (/ (* gross-amount (var-get platform-fee-percentage)) u100)))
    (- gross-amount platform-fee)
  )
)

;; Check if consent is still valid
(define-private (is-consent-valid (consent-data { granted-block: uint, expiry-block: uint, revoked: bool }))
  (and 
    (not (get revoked consent-data))
    (> (get expiry-block consent-data) block-height)
  )
)

;; Validate data sensitivity level
(define-private (is-valid-sensitivity (level uint))
  (and (>= level u1) (<= level u5))
)

;; Check if requester is in restricted list
(define-private (is-restricted-entity (patient-address principal) (requester principal))
  (match (map-get? sovereignty-profiles { patient-address: patient-address })
    profile (is-some (index-of (get restricted-entities profile) requester))
    false
  )
)

;; Public Functions

;; Register medical data record
(define-public (register-medical-data (data-type (string-ascii 50))
                                    (data-hash (string-ascii 64))
                                    (metadata (string-ascii 300))
                                    (sensitivity-level uint)
                                    (monetization-rate uint))
  (let ((data-id (var-get next-data-id)))
    (asserts! (> (len data-type) u0) ERR_INVALID_PARAMETERS)
    (asserts! (is-eq (len data-hash) u64) ERR_INVALID_PARAMETERS)
    (asserts! (is-valid-sensitivity sensitivity-level) ERR_INVALID_PARAMETERS)
    
    (map-set medical-data-records 
      { data-id: data-id }
      {
        patient-address: tx-sender,
        data-type: data-type,
        data-hash: data-hash,
        metadata: metadata,
        sensitivity-level: sensitivity-level,
        monetization-rate: monetization-rate,
        created-block: block-height,
        last-updated: block-height,
        active: true,
        access-count: u0
      }
    )
    
    ;; Update patient data registry
    (match (map-get? patient-data-registry { patient-address: tx-sender })
      existing-registry 
        (map-set patient-data-registry 
          { patient-address: tx-sender }
          { data-ids: (unwrap! (as-max-len? (append (get data-ids existing-registry) data-id) u50) ERR_INVALID_PARAMETERS) })
      (map-set patient-data-registry 
        { patient-address: tx-sender }
        { data-ids: (list data-id) })
    )
    
    (var-set next-data-id (+ data-id u1))
    (var-set total-data-records (+ (var-get total-data-records) u1))
    
    (ok data-id)
  )
)

;; Setup sovereignty profile
(define-public (setup-sovereignty-profile (default-duration uint)
                                        (min-compensation uint)
                                        (auto-approve-research bool)
                                        (privacy-level uint))
  (begin
    (asserts! (is-valid-consent-duration default-duration) ERR_INVALID_PARAMETERS)
    (asserts! (is-valid-sensitivity privacy-level) ERR_INVALID_PARAMETERS)
    
    (map-set sovereignty-profiles 
      { patient-address: tx-sender }
      {
        default-consent-duration: default-duration,
        minimum-compensation: min-compensation,
        auto-approve-research: auto-approve-research,
        restricted-entities: (list),
        preferred-compensation-token: "STX",
        privacy-level: privacy-level,
        total-data-records: u0,
        total-earnings: u0
      }
    )
    
    (ok true)
  )
)

;; Request data access
(define-public (request-data-access (patient-address principal)
                                  (data-id uint)
                                  (purpose (string-ascii 200))
                                  (offered-compensation uint)
                                  (access-duration uint))
  (let ((request-id (var-get next-request-id))
        (data-record (unwrap! (map-get? medical-data-records { data-id: data-id }) ERR_DATA_NOT_FOUND)))
    
    (asserts! (is-eq (get patient-address data-record) patient-address) ERR_INVALID_PARAMETERS)
    (asserts! (get active data-record) ERR_DATA_NOT_FOUND)
    (asserts! (not (is-restricted-entity patient-address tx-sender)) ERR_NOT_AUTHORIZED)
    (asserts! (> offered-compensation u0) ERR_INSUFFICIENT_PAYMENT)
    (asserts! (is-valid-consent-duration access-duration) ERR_INVALID_PARAMETERS)
    
    (map-set access-requests 
      { request-id: request-id }
      {
        requester-address: tx-sender,
        patient-address: patient-address,
        data-id: data-id,
        purpose: purpose,
        offered-compensation: offered-compensation,
        requested-block: block-height,
        status: "pending",
        response-block: u0,
        access-duration: access-duration
      }
    )
    
    (var-set next-request-id (+ request-id u1))
    
    (ok request-id)
  )
)

;; Grant data access consent
(define-public (grant-data-consent (request-id uint) (consent-terms (string-ascii 400)))
  (let ((request-data (unwrap! (map-get? access-requests { request-id: request-id }) ERR_DATA_NOT_FOUND))
        (consent-id (var-get next-consent-id)))
    
    (asserts! (is-eq tx-sender (get patient-address request-data)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get status request-data) "pending") ERR_INVALID_CONSENT)
    
    (let ((expiry-block (+ block-height (get access-duration request-data)))
          (compensation (calculate-net-compensation (get offered-compensation request-data))))
      
      ;; Create consent record
      (map-set data-consents 
        { consent-id: consent-id }
        {
          patient-address: tx-sender,
          data-id: (get data-id request-data),
          requester-address: (get requester-address request-data),
          purpose: (get purpose request-data),
          consent-type: "ongoing",
          granted-block: block-height,
          expiry-block: expiry-block,
          revoked: false,
          compensation-amount: compensation,
          terms: consent-terms
        }
      )
      
      ;; Update request status
      (map-set access-requests 
        { request-id: request-id }
        (merge request-data { status: "approved", response-block: block-height })
      )
      
      ;; Update monetization tracking
      (match (map-get? monetization-records { patient-address: tx-sender, data-id: (get data-id request-data) })
        existing-record 
          (map-set monetization-records 
            { patient-address: tx-sender, data-id: (get data-id request-data) }
            {
              total-earned: (+ (get total-earned existing-record) compensation),
              access-count: (+ (get access-count existing-record) u1),
              last-access-block: block-height,
              average-rate: (/ (+ (get total-earned existing-record) compensation) (+ (get access-count existing-record) u1)),
              total-requests: (+ (get total-requests existing-record) u1),
              approved-requests: (+ (get approved-requests existing-record) u1)
            })
        (map-set monetization-records 
          { patient-address: tx-sender, data-id: (get data-id request-data) }
          {
            total-earned: compensation,
            access-count: u1,
            last-access-block: block-height,
            average-rate: compensation,
            total-requests: u1,
            approved-requests: u1
          })
      )
      
      (var-set next-consent-id (+ consent-id u1))
      
      (ok consent-id)
    )
  )
)

;; Revoke data consent
(define-public (revoke-data-consent (consent-id uint))
  (let ((consent-data (unwrap! (map-get? data-consents { consent-id: consent-id }) ERR_DATA_NOT_FOUND)))
    
    (asserts! (is-eq tx-sender (get patient-address consent-data)) ERR_NOT_AUTHORIZED)
    (asserts! (not (get revoked consent-data)) ERR_ALREADY_REVOKED)
    
    (map-set data-consents 
      { consent-id: consent-id }
      (merge consent-data { revoked: true })
    )
    
    (ok true)
  )
)

;; Log data usage
(define-public (log-data-usage (data-id uint)
                             (patient-address principal)
                             (consent-id uint)
                             (purpose (string-ascii 200))
                             (compensation-paid uint)
                             (data-portions (string-ascii 100)))
  (let ((consent-data (unwrap! (map-get? data-consents { consent-id: consent-id }) ERR_DATA_NOT_FOUND))
        (data-record (unwrap! (map-get? medical-data-records { data-id: data-id }) ERR_DATA_NOT_FOUND)))
    
    (asserts! (is-eq tx-sender (get requester-address consent-data)) ERR_NOT_AUTHORIZED)
    (asserts! (is-eq (get patient-address consent-data) patient-address) ERR_INVALID_PARAMETERS)
    (asserts! (and 
                (not (get revoked consent-data))
                (> (get expiry-block consent-data) block-height)) ERR_EXPIRED_CONSENT)
    
    (map-set data-usage-logs 
      { data-id: data-id, accessor-address: tx-sender, access-block: block-height }
      {
        purpose: purpose,
        compensation-paid: compensation-paid,
        consent-id: consent-id,
        usage-duration: u1, ;; Could be extended for longer access periods
        data-portions-accessed: data-portions
      }
    )
    
    ;; Update access count in data record
    (map-set medical-data-records 
      { data-id: data-id }
      (merge data-record { access-count: (+ (get access-count data-record) u1) })
    )
    
    (ok true)
  )
)

;; Read-only functions

;; Get medical data record
(define-read-only (get-medical-data-record (data-id uint))
  (map-get? medical-data-records { data-id: data-id })
)

;; Get data consent details
(define-read-only (get-data-consent (consent-id uint))
  (map-get? data-consents { consent-id: consent-id })
)

;; Get access request details
(define-read-only (get-access-request (request-id uint))
  (map-get? access-requests { request-id: request-id })
)

;; Get monetization record
(define-read-only (get-monetization-record (patient-address principal) (data-id uint))
  (map-get? monetization-records { patient-address: patient-address, data-id: data-id })
)

;; Get sovereignty profile
(define-read-only (get-sovereignty-profile (patient-address principal))
  (map-get? sovereignty-profiles { patient-address: patient-address })
)

;; Get patient data registry
(define-read-only (get-patient-data-registry (patient-address principal))
  (map-get? patient-data-registry { patient-address: patient-address })
)

;; Get data usage log
(define-read-only (get-data-usage-log (data-id uint) (accessor-address principal) (access-block uint))
  (map-get? data-usage-logs { data-id: data-id, accessor-address: accessor-address, access-block: access-block })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-data-records: (var-get total-data-records),
    next-data-id: (var-get next-data-id),
    next-consent-id: (var-get next-consent-id),
    next-request-id: (var-get next-request-id),
    platform-fee-percentage: (var-get platform-fee-percentage)
  }
)
