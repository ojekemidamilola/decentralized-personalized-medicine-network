;; Personalized Treatment Matcher Smart Contract
;; Matches patients with personalized treatments using genomic and lifestyle data
;; Coordinates precision medicine protocols and tracks therapy outcomes

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_PATIENT_NOT_FOUND (err u101))
(define-constant ERR_TREATMENT_NOT_FOUND (err u102))
(define-constant ERR_INVALID_DATA (err u103))
(define-constant ERR_ALREADY_EXISTS (err u104))
(define-constant ERR_TREATMENT_INCOMPATIBLE (err u105))

;; Data Variables
(define-data-var next-patient-id uint u1)
(define-data-var next-treatment-id uint u1)
(define-data-var next-protocol-id uint u1)
(define-data-var total-patients uint u0)
(define-data-var total-treatments uint u0)

;; Data Maps

;; Patient registry with genomic and lifestyle data
(define-map patients 
  { patient-id: uint }
  {
    patient-address: principal,
    genomic-profile: (string-ascii 500),
    lifestyle-score: uint,
    medical-history: (string-ascii 1000),
    age: uint,
    gender: (string-ascii 10),
    active: bool,
    registration-block: uint
  }
)

;; Treatment protocols database
(define-map treatments 
  { treatment-id: uint }
  {
    name: (string-ascii 100),
    description: (string-ascii 500),
    target-genomic-markers: (string-ascii 300),
    efficacy-score: uint,
    side-effects-profile: (string-ascii 300),
    minimum-age: uint,
    maximum-age: uint,
    contraindications: (string-ascii 400),
    active: bool,
    created-by: principal
  }
)

;; Patient-treatment matches
(define-map treatment-matches 
  { patient-id: uint, treatment-id: uint }
  {
    compatibility-score: uint,
    recommendation-strength: uint,
    matching-markers: (string-ascii 300),
    risk-assessment: uint,
    created-block: uint,
    status: (string-ascii 20)
  }
)

;; Treatment outcomes tracking
(define-map treatment-outcomes 
  { patient-id: uint, treatment-id: uint }
  {
    outcome-score: uint,
    effectiveness-rating: uint,
    side-effects-experienced: (string-ascii 300),
    duration-days: uint,
    improvement-metrics: (string-ascii 200),
    completed: bool,
    outcome-block: uint
  }
)

;; Precision medicine protocols
(define-map medicine-protocols 
  { protocol-id: uint }
  {
    name: (string-ascii 100),
    description: (string-ascii 400),
    required-markers: (string-ascii 300),
    success-rate: uint,
    patient-count: uint,
    active: bool,
    created-by: principal
  }
)

;; Patient addresses to IDs mapping
(define-map patient-addresses 
  { patient-address: principal }
  { patient-id: uint }
)

;; Private Functions

;; Calculate compatibility score between patient and treatment
(define-private (calculate-compatibility (patient-genomic (string-ascii 500)) 
                                       (treatment-markers (string-ascii 300))
                                       (lifestyle-score uint)
                                       (age uint))
  ;; Simplified compatibility calculation based on multiple factors
  (let ((base-score u50)
        (age-factor (if (and (>= age u18) (<= age u65)) u20 u10))
        (lifestyle-factor (if (>= lifestyle-score u70) u15 u5))
        (genomic-factor u15)) ;; Simplified - in real implementation would analyze actual markers
    (+ base-score age-factor lifestyle-factor genomic-factor)
  )
)

;; Validate genomic profile format
(define-private (is-valid-genomic-profile (profile (string-ascii 500)))
  (> (len profile) u10) ;; Basic validation - profile should be substantial
)

;; Check treatment compatibility with patient constraints
(define-private (is-treatment-compatible (patient-age uint) 
                                       (treatment-min-age uint)
                                       (treatment-max-age uint))
  (and (>= patient-age treatment-min-age) (<= patient-age treatment-max-age))
)

;; Public Functions

;; Register a new patient with genomic and lifestyle data
(define-public (register-patient (genomic-profile (string-ascii 500))
                                (lifestyle-score uint)
                                (medical-history (string-ascii 1000))
                                (age uint)
                                (gender (string-ascii 10)))
  (let ((patient-id (var-get next-patient-id)))
    (asserts! (is-valid-genomic-profile genomic-profile) ERR_INVALID_DATA)
    (asserts! (<= lifestyle-score u100) ERR_INVALID_DATA)
    (asserts! (> age u0) ERR_INVALID_DATA)
    (asserts! (is-none (map-get? patient-addresses { patient-address: tx-sender })) ERR_ALREADY_EXISTS)
    
    (map-set patients 
      { patient-id: patient-id }
      {
        patient-address: tx-sender,
        genomic-profile: genomic-profile,
        lifestyle-score: lifestyle-score,
        medical-history: medical-history,
        age: age,
        gender: gender,
        active: true,
        registration-block: block-height
      }
    )
    
    (map-set patient-addresses 
      { patient-address: tx-sender }
      { patient-id: patient-id }
    )
    
    (var-set next-patient-id (+ patient-id u1))
    (var-set total-patients (+ (var-get total-patients) u1))
    
    (ok patient-id)
  )
)

;; Add a new treatment protocol
(define-public (add-treatment (name (string-ascii 100))
                             (description (string-ascii 500))
                             (target-markers (string-ascii 300))
                             (efficacy-score uint)
                             (side-effects (string-ascii 300))
                             (min-age uint)
                             (max-age uint)
                             (contraindications (string-ascii 400)))
  (let ((treatment-id (var-get next-treatment-id)))
    (asserts! (> (len name) u0) ERR_INVALID_DATA)
    (asserts! (<= efficacy-score u100) ERR_INVALID_DATA)
    (asserts! (< min-age max-age) ERR_INVALID_DATA)
    
    (map-set treatments 
      { treatment-id: treatment-id }
      {
        name: name,
        description: description,
        target-genomic-markers: target-markers,
        efficacy-score: efficacy-score,
        side-effects-profile: side-effects,
        minimum-age: min-age,
        maximum-age: max-age,
        contraindications: contraindications,
        active: true,
        created-by: tx-sender
      }
    )
    
    (var-set next-treatment-id (+ treatment-id u1))
    (var-set total-treatments (+ (var-get total-treatments) u1))
    
    (ok treatment-id)
  )
)

;; Match patient with compatible treatments
(define-public (match-patient-treatment (patient-id uint) (treatment-id uint))
  (let ((patient-data (unwrap! (map-get? patients { patient-id: patient-id }) ERR_PATIENT_NOT_FOUND))
        (treatment-data (unwrap! (map-get? treatments { treatment-id: treatment-id }) ERR_TREATMENT_NOT_FOUND)))
    
    (asserts! (get active patient-data) ERR_INVALID_DATA)
    (asserts! (get active treatment-data) ERR_INVALID_DATA)
    
    (asserts! (is-treatment-compatible 
                (get age patient-data)
                (get minimum-age treatment-data)
                (get maximum-age treatment-data)) ERR_TREATMENT_INCOMPATIBLE)
    
    (let ((compatibility-score (calculate-compatibility 
                                (get genomic-profile patient-data)
                                (get target-genomic-markers treatment-data)
                                (get lifestyle-score patient-data)
                                (get age patient-data)))
          (recommendation-strength (if (>= compatibility-score u80) u5
                                    (if (>= compatibility-score u60) u4
                                      (if (>= compatibility-score u40) u3 u2))))
          (risk-score (- u100 (get efficacy-score treatment-data))))
      
      (map-set treatment-matches 
        { patient-id: patient-id, treatment-id: treatment-id }
        {
          compatibility-score: compatibility-score,
          recommendation-strength: recommendation-strength,
          matching-markers: (get target-genomic-markers treatment-data),
          risk-assessment: risk-score,
          created-block: block-height,
          status: "recommend"
        }
      )
      
      (ok { compatibility-score: compatibility-score, recommendation-strength: recommendation-strength })
    )
  )
)

;; Record treatment outcome
(define-public (record-treatment-outcome (patient-id uint)
                                       (treatment-id uint)
                                       (outcome-score uint)
                                       (effectiveness uint)
                                       (side-effects (string-ascii 300))
                                       (duration uint)
                                       (improvements (string-ascii 200)))
  (let ((patient-data (unwrap! (map-get? patients { patient-id: patient-id }) ERR_PATIENT_NOT_FOUND))
        (match-data (unwrap! (map-get? treatment-matches 
                                      { patient-id: patient-id, treatment-id: treatment-id }) 
                             ERR_TREATMENT_NOT_FOUND)))
    
    (asserts! (or (is-eq tx-sender (get patient-address patient-data))
                  (is-eq tx-sender CONTRACT_OWNER)) ERR_NOT_AUTHORIZED)
    (asserts! (<= outcome-score u100) ERR_INVALID_DATA)
    (asserts! (<= effectiveness u100) ERR_INVALID_DATA)
    
    (map-set treatment-outcomes 
      { patient-id: patient-id, treatment-id: treatment-id }
      {
        outcome-score: outcome-score,
        effectiveness-rating: effectiveness,
        side-effects-experienced: side-effects,
        duration-days: duration,
        improvement-metrics: improvements,
        completed: true,
        outcome-block: block-height
      }
    )
    
    (ok true)
  )
)

;; Create precision medicine protocol
(define-public (create-medicine-protocol (name (string-ascii 100))
                                       (description (string-ascii 400))
                                       (required-markers (string-ascii 300))
                                       (success-rate uint))
  (let ((protocol-id (var-get next-protocol-id)))
    (asserts! (> (len name) u0) ERR_INVALID_DATA)
    (asserts! (<= success-rate u100) ERR_INVALID_DATA)
    
    (map-set medicine-protocols 
      { protocol-id: protocol-id }
      {
        name: name,
        description: description,
        required-markers: required-markers,
        success-rate: success-rate,
        patient-count: u0,
        active: true,
        created-by: tx-sender
      }
    )
    
    (var-set next-protocol-id (+ protocol-id u1))
    
    (ok protocol-id)
  )
)

;; Read-only functions

;; Get patient information
(define-read-only (get-patient (patient-id uint))
  (map-get? patients { patient-id: patient-id })
)

;; Get treatment information
(define-read-only (get-treatment (treatment-id uint))
  (map-get? treatments { treatment-id: treatment-id })
)

;; Get treatment match details
(define-read-only (get-treatment-match (patient-id uint) (treatment-id uint))
  (map-get? treatment-matches { patient-id: patient-id, treatment-id: treatment-id })
)

;; Get treatment outcome
(define-read-only (get-treatment-outcome (patient-id uint) (treatment-id uint))
  (map-get? treatment-outcomes { patient-id: patient-id, treatment-id: treatment-id })
)

;; Get patient ID by address
(define-read-only (get-patient-id (patient-address principal))
  (map-get? patient-addresses { patient-address: patient-address })
)

;; Get protocol information
(define-read-only (get-medicine-protocol (protocol-id uint))
  (map-get? medicine-protocols { protocol-id: protocol-id })
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-patients: (var-get total-patients),
    total-treatments: (var-get total-treatments),
    next-patient-id: (var-get next-patient-id),
    next-treatment-id: (var-get next-treatment-id),
    next-protocol-id: (var-get next-protocol-id)
  }
)
