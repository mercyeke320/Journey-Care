;; Travel Insurance Protocol Smart Contract
;; A blockchain-based travel insurance platform enabling travelers to purchase coverage,
;; file claims for travel disruptions, and receive automated payouts through smart contracts.
;; Supports multiple coverage tiers, various incident types (cancellations, delays, medical),
;; and provides transparent, trustless insurance claim processing on the blockchain.

;; Error constants for operation validation and access control
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INVALID-POLICY-PARAMS (err u101))
(define-constant ERR-POLICY-EXPIRED (err u102))
(define-constant ERR-INSUFFICIENT-TREASURY (err u103))
(define-constant ERR-DUPLICATE-CLAIM (err u104))
(define-constant ERR-INVALID-CLAIM-PARAMS (err u105))
(define-constant ERR-CLAIM-WINDOW-EXPIRED (err u106))
(define-constant ERR-ALREADY-PROCESSED (err u107))
(define-constant ERR-INVALID-AMOUNT (err u108))
(define-constant ERR-POLICY-NOT-ACTIVE (err u109))
(define-constant ERR-INVALID-DATE-RANGE (err u110))
(define-constant ERR-POLICY-LIMIT-EXCEEDED (err u111))
(define-constant ERR-CLAIM-LIMIT-EXCEEDED (err u112))
(define-constant ERR-INVALID-PARAMETER (err u113))
(define-constant ERR-INVALID-STRING-INPUT (err u114))

;; Financial and temporal constraints for policy validation
(define-constant min-premium-amount u100000)
(define-constant max-coverage-amount u100000000000)
(define-constant min-trip-days u1)
(define-constant max-trip-days u365)
(define-constant claim-window-blocks u4320)
(define-constant max-policy-id u1000000)
(define-constant max-claim-id u1000000)
(define-constant blocks-per-day u144)

;; Policy lifecycle status constants
(define-constant status-active u1)
(define-constant status-expired u2)
(define-constant status-cancelled u3)
(define-constant status-claimed u4)

;; Claim processing status constants
(define-constant claim-pending u1)
(define-constant claim-approved u2)
(define-constant claim-rejected u3)
(define-constant claim-paid u4)

;; Travel incident type identifiers
(define-constant incident-cancellation u1)
(define-constant incident-delay u2)
(define-constant incident-baggage u3)
(define-constant incident-medical u4)
(define-constant incident-interruption u5)

;; Coverage tier level constants
(define-constant tier-basic u1)
(define-constant tier-standard u2)
(define-constant tier-premium u3)

;; Protocol state tracking variables
(define-data-var policy-id-counter uint u0)
(define-data-var claim-id-counter uint u0)
(define-data-var premiums-collected uint u0)
(define-data-var claims-paid-total uint u0)
(define-data-var treasury-balance uint u0)
(define-data-var protocol-admin principal tx-sender)

;; Primary policy storage mapping with comprehensive trip details
(define-map policies
  { policy-id: uint }
  {
    policyholder: principal,
    premium-amount: uint,
    coverage-limit: uint,
    departure-block: uint,
    return-block: uint,
    destination: (string-ascii 100),
    status: uint,
    created-at: uint,
    tier: uint
  }
)

;; Claim records with incident documentation and processing metadata
(define-map claims
  { claim-id: uint }
  {
    policy-id: uint,
    claimant: principal,
    incident-type: uint,
    requested-amount: uint,
    description: (string-ascii 500),
    evidence-hash: (string-ascii 64),
    status: uint,
    submitted-at: uint,
    processed-at: (optional uint),
    processor: (optional principal)
  }
)

;; User-to-policies relationship tracking
(define-map user-policies
  { user: principal }
  { policy-ids: (list 50 uint) }
)

;; Policy-to-claims relationship tracking
(define-map policy-claims
  { policy-id: uint }
  { claim-ids: (list 10 uint) }
)

;; Coverage rates by tier and incident type (in basis points)
(define-map coverage-rates
  { tier: uint }
  { 
    cancellation-rate: uint,
    delay-rate: uint,
    baggage-rate: uint,
    medical-rate: uint,
    interruption-rate: uint
  }
)

;; Authorized claim processor registry
(define-map authorized-processors
  { processor: principal }
  { authorized: bool }
)

;; Initialize basic tier coverage rates (50%, 10%, 20%, 80%, 40%)
(map-set coverage-rates { tier: tier-basic }
  {
    cancellation-rate: u5000,
    delay-rate: u1000,
    baggage-rate: u2000,
    medical-rate: u8000,
    interruption-rate: u4000
  }
)

;; Initialize standard tier coverage rates (75%, 20%, 30%, 100%, 60%)
(map-set coverage-rates { tier: tier-standard }
  {
    cancellation-rate: u7500,
    delay-rate: u2000,
    baggage-rate: u3000,
    medical-rate: u10000,
    interruption-rate: u6000
  }
)

;; Initialize premium tier coverage rates (100%, 30%, 50%, 100%, 80%)
(map-set coverage-rates { tier: tier-premium }
  {
    cancellation-rate: u10000,
    delay-rate: u3000,
    baggage-rate: u5000,
    medical-rate: u10000,
    interruption-rate: u8000
  }
)

;; Validates coverage amount is within acceptable range
(define-private (valid-coverage-amount (amount uint))
  (and (>= amount min-premium-amount) (<= amount max-coverage-amount))
)

;; Validates tier selection is one of the defined tiers
(define-private (valid-tier (tier uint))
  (and (>= tier tier-basic) (<= tier tier-premium))
)

;; Validates incident type is recognized
(define-private (valid-incident (incident uint))
  (and (>= incident incident-cancellation) (<= incident incident-interruption))
)

;; Validates policy ID is within acceptable bounds
(define-private (valid-policy-id (id uint))
  (and (> id u0) (<= id max-policy-id))
)

;; Validates claim ID is within acceptable bounds
(define-private (valid-claim-id (id uint))
  (and (> id u0) (<= id max-claim-id))
)

;; Validates amount is positive and non-zero
(define-private (positive-amount (amount uint))
  (> amount u0)
)

;; Validates destination string is not empty
(define-private (valid-destination (destination (string-ascii 100)))
  (> (len destination) u0)
)

;; Validates description text is not empty
(define-private (valid-description (description (string-ascii 500)))
  (> (len description) u0)
)

;; Validates evidence hash format and length
(define-private (valid-evidence (hash (string-ascii 64)))
  (and (> (len hash) u0) (<= (len hash) u64))
)

;; Validates processor is not the contract itself
(define-private (valid-processor (processor principal))
  (not (is-eq processor (as-contract tx-sender)))
)

;; Calculates premium based on coverage, duration, and tier
(define-private (calculate-premium (coverage uint) (days uint) (tier uint))
  (let
    (
      (base-rate (if (is-eq tier tier-basic) u50
                  (if (is-eq tier tier-standard) u75 u100)))
      (duration-factor (if (<= days u7) u100
                        (if (<= days u30) u150 u200)))
    )
    (/ (* (* coverage base-rate) duration-factor) u1000000)
  )
)

;; Validates trip dates are logical and within limits
(define-private (valid-trip-dates (departure uint) (return uint))
  (let
    (
      (now block-height)
      (duration (- return departure))
    )
    (and
      (> departure now)
      (> return departure)
      (>= duration (* min-trip-days blocks-per-day))
      (<= duration (* max-trip-days blocks-per-day))
    )
  )
)

;; Calculates maximum payout for policy and incident type
(define-private (get-max-payout (policy-id uint) (incident uint))
  (match (map-get? policies { policy-id: policy-id })
    policy
      (match (map-get? coverage-rates { tier: (get tier policy) })
        rates
          (let
            (
              (coverage (get coverage-limit policy))
              (rate (if (is-eq incident incident-cancellation) (get cancellation-rate rates)
                     (if (is-eq incident incident-delay) (get delay-rate rates)
                     (if (is-eq incident incident-baggage) (get baggage-rate rates)
                     (if (is-eq incident incident-medical) (get medical-rate rates)
                         (get interruption-rate rates))))))
            )
            (some (/ (* coverage rate) u10000))
          )
        none
      )
    none
  )
)

;; Adds policy ID to user's policy list
(define-private (add-policy-to-user (user principal) (policy-id uint))
  (let
    (
      (current-policies (default-to (list) 
                         (get policy-ids (map-get? user-policies { user: user }))))
    )
    (match (as-max-len? (append current-policies policy-id) u50)
      updated (begin
        (map-set user-policies { user: user } { policy-ids: updated })
        (ok true)
      )
      ERR-POLICY-LIMIT-EXCEEDED
    )
  )
)

;; Adds claim ID to policy's claim list
(define-private (add-claim-to-policy (policy-id uint) (claim-id uint))
  (let
    (
      (current-claims (default-to (list) 
                       (get claim-ids (map-get? policy-claims { policy-id: policy-id }))))
    )
    (match (as-max-len? (append current-claims claim-id) u10)
      updated (begin
        (map-set policy-claims { policy-id: policy-id } { claim-ids: updated })
        (ok true)
      )
      ERR-CLAIM-LIMIT-EXCEEDED
    )
  )
)

;; Creates a new travel insurance policy with premium payment
(define-public (buy-policy 
  (coverage uint)
  (departure uint) 
  (return uint)
  (destination (string-ascii 100))
  (tier uint))
  (let
    (
      (new-id (+ (var-get policy-id-counter) u1))
      (now block-height)
      (days (/ (- return departure) blocks-per-day))
    )
    (asserts! (valid-coverage-amount coverage) ERR-INVALID-AMOUNT)
    (asserts! (valid-tier tier) ERR-INVALID-POLICY-PARAMS)
    (asserts! (valid-destination destination) ERR-INVALID-STRING-INPUT)
    (asserts! (valid-trip-dates departure return) ERR-INVALID-DATE-RANGE)
    
    (let
      (
        (premium (calculate-premium coverage days tier))
      )
      (asserts! (>= premium min-premium-amount) ERR-INVALID-AMOUNT)
      (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
      
      (map-set policies
        { policy-id: new-id }
        {
          policyholder: tx-sender,
          premium-amount: premium,
          coverage-limit: coverage,
          departure-block: departure,
          return-block: return,
          destination: destination,
          status: status-active,
          created-at: now,
          tier: tier
        }
      )
      
      (var-set policy-id-counter new-id)
      (var-set premiums-collected (+ (var-get premiums-collected) premium))
      (var-set treasury-balance (+ (var-get treasury-balance) premium))
      (try! (add-policy-to-user tx-sender new-id))
      
      (ok new-id)
    )
  )
)

;; Submits a claim for a travel incident
(define-public (file-claim
  (policy-id uint)
  (incident uint)
  (amount uint)
  (description (string-ascii 500))
  (evidence (string-ascii 64)))
  (let
    (
      (new-id (+ (var-get claim-id-counter) u1))
      (now block-height)
    )
    (asserts! (valid-policy-id policy-id) ERR-INVALID-POLICY-PARAMS)
    (asserts! (valid-incident incident) ERR-INVALID-CLAIM-PARAMS)
    (asserts! (positive-amount amount) ERR-INVALID-AMOUNT)
    (asserts! (valid-description description) ERR-INVALID-STRING-INPUT)
    (asserts! (valid-evidence evidence) ERR-INVALID-STRING-INPUT)
    
    (let
      (
        (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-INVALID-POLICY-PARAMS))
        (max-payout (unwrap! (get-max-payout policy-id incident) ERR-INVALID-CLAIM-PARAMS))
      )
      (asserts! (is-eq tx-sender (get policyholder policy)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (is-eq (get status policy) status-active) ERR-POLICY-NOT-ACTIVE)
      (asserts! (<= amount max-payout) ERR-INVALID-AMOUNT)
      (asserts! (<= now (+ (get return-block policy) claim-window-blocks)) ERR-CLAIM-WINDOW-EXPIRED)
      
      (map-set claims
        { claim-id: new-id }
        {
          policy-id: policy-id,
          claimant: tx-sender,
          incident-type: incident,
          requested-amount: amount,
          description: description,
          evidence-hash: evidence,
          status: claim-pending,
          submitted-at: now,
          processed-at: none,
          processor: none
        }
      )
      
      (var-set claim-id-counter new-id)
      (try! (add-claim-to-policy policy-id new-id))
      
      (ok new-id)
    )
  )
)

;; Reviews and approves or rejects a pending claim
(define-public (review-claim (claim-id uint) (approve bool))
  (let
    (
      (now block-height)
      (new-status (if approve claim-approved claim-rejected))
    )
    (asserts! (valid-claim-id claim-id) ERR-INVALID-CLAIM-PARAMS)
    (asserts! (or 
      (is-eq tx-sender (var-get protocol-admin))
      (default-to false (get authorized (map-get? authorized-processors { processor: tx-sender }))))
      ERR-UNAUTHORIZED-ACCESS)
    
    (let
      (
        (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-INVALID-CLAIM-PARAMS))
      )
      (asserts! (is-eq (get status claim) claim-pending) ERR-ALREADY-PROCESSED)
      
      (map-set claims
        { claim-id: claim-id }
        (merge claim {
          status: new-status,
          processed-at: (some now),
          processor: (some tx-sender)
        })
      )
      
      (ok approve)
    )
  )
)

;; Pays out an approved claim to the policyholder
(define-public (pay-claim (claim-id uint))
  (begin
    (asserts! (valid-claim-id claim-id) ERR-INVALID-CLAIM-PARAMS)
    
    (let
      (
        (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-INVALID-CLAIM-PARAMS))
        (payout (get requested-amount claim))
      )
      (asserts! (is-eq (get status claim) claim-approved) ERR-INVALID-CLAIM-PARAMS)
      (asserts! (>= (var-get treasury-balance) payout) ERR-INSUFFICIENT-TREASURY)
      
      (try! (as-contract (stx-transfer? payout tx-sender (get claimant claim))))
      
      (map-set claims
        { claim-id: claim-id }
        (merge claim { status: claim-paid })
      )
      
      (var-set treasury-balance (- (var-get treasury-balance) payout))
      (var-set claims-paid-total (+ (var-get claims-paid-total) payout))
      
      (ok payout)
    )
  )
)

;; Automatically processes and pays flight delay claims
(define-public (auto-pay-delay (claim-id uint))
  (begin
    (asserts! (valid-claim-id claim-id) ERR-INVALID-CLAIM-PARAMS)
    
    (let
      (
        (claim (unwrap! (map-get? claims { claim-id: claim-id }) ERR-INVALID-CLAIM-PARAMS))
        (payout (get requested-amount claim))
      )
      (asserts! (is-eq (get incident-type claim) incident-delay) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (is-eq (get status claim) claim-pending) ERR-ALREADY-PROCESSED)
      (asserts! (>= (var-get treasury-balance) payout) ERR-INSUFFICIENT-TREASURY)
      
      (map-set claims
        { claim-id: claim-id }
        (merge claim {
          status: claim-paid,
          processed-at: (some block-height),
          processor: (some (as-contract tx-sender))
        })
      )
      
      (try! (as-contract (stx-transfer? payout tx-sender (get claimant claim))))
      (var-set treasury-balance (- (var-get treasury-balance) payout))
      (var-set claims-paid-total (+ (var-get claims-paid-total) payout))
      
      (ok payout)
    )
  )
)

;; Cancels an active policy before departure with partial refund
(define-public (cancel-policy (policy-id uint))
  (begin
    (asserts! (valid-policy-id policy-id) ERR-INVALID-POLICY-PARAMS)
    
    (let
      (
        (policy (unwrap! (map-get? policies { policy-id: policy-id }) ERR-INVALID-POLICY-PARAMS))
        (now block-height)
        (refund (/ (get premium-amount policy) u2))
      )
      (asserts! (is-eq tx-sender (get policyholder policy)) ERR-UNAUTHORIZED-ACCESS)
      (asserts! (is-eq (get status policy) status-active) ERR-POLICY-NOT-ACTIVE)
      (asserts! (> (get departure-block policy) now) ERR-POLICY-EXPIRED)
      
      (map-set policies
        { policy-id: policy-id }
        (merge policy { status: status-cancelled })
      )
      
      (try! (as-contract (stx-transfer? refund tx-sender (get policyholder policy))))
      (var-set treasury-balance (- (var-get treasury-balance) refund))
      
      (ok refund)
    )
  )
)

;; Adds funds to the protocol treasury
(define-public (add-treasury-funds (amount uint))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-admin)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (positive-amount amount) ERR-INVALID-AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok amount)
  )
)

;; Authorizes an address to process claims
(define-public (authorize-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-admin)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (valid-processor processor) ERR-INVALID-PARAMETER)
    (map-set authorized-processors { processor: processor } { authorized: true })
    (ok true)
  )
)

;; Revokes claim processing authorization
(define-public (revoke-processor (processor principal))
  (begin
    (asserts! (is-eq tx-sender (var-get protocol-admin)) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (valid-processor processor) ERR-INVALID-PARAMETER)
    (map-set authorized-processors { processor: processor } { authorized: false })
    (ok true)
  )
)

;; Retrieves policy details by ID
(define-read-only (get-policy (policy-id uint))
  (if (valid-policy-id policy-id)
    (map-get? policies { policy-id: policy-id })
    none
  )
)

;; Retrieves claim details by ID
(define-read-only (get-claim (claim-id uint))
  (if (valid-claim-id claim-id)
    (map-get? claims { claim-id: claim-id })
    none
  )
)

;; Retrieves all policies owned by a user
(define-read-only (get-user-policies (user principal))
  (map-get? user-policies { user: user })
)

;; Retrieves all claims for a policy
(define-read-only (get-policy-claims (policy-id uint))
  (if (valid-policy-id policy-id)
    (map-get? policy-claims { policy-id: policy-id })
    none
  )
)

;; Retrieves protocol statistics and metrics
(define-read-only (get-protocol-stats)
  {
    total-policies: (var-get policy-id-counter),
    total-claims: (var-get claim-id-counter),
    premiums-collected: (var-get premiums-collected),
    claims-paid: (var-get claims-paid-total),
    treasury: (var-get treasury-balance)
  }
)

;; Retrieves coverage rates for a tier
(define-read-only (get-tier-rates (tier uint))
  (if (valid-tier tier)
    (map-get? coverage-rates { tier: tier })
    none
  )
)

;; Calculates premium quote for policy parameters
(define-read-only (quote-premium (coverage uint) (departure uint) (return uint) (tier uint))
  (if (and 
        (valid-coverage-amount coverage)
        (valid-tier tier)
        (valid-trip-dates departure return))
    (let
      (
        (days (/ (- return departure) blocks-per-day))
      )
      (ok (calculate-premium coverage days tier))
    )
    ERR-INVALID-POLICY-PARAMS
  )
)

;; Checks if an address is authorized to process claims
(define-read-only (is-authorized (processor principal))
  (default-to false (get authorized (map-get? authorized-processors { processor: processor })))
)