;; Aviation Carbon Emissions Trading And Compliance Platform Contract
;; A decentralized system for tracking airline carbon footprints, facilitating carbon credit
;; marketplace transactions, enforcing environmental regulations, and monitoring sustainability goals

;; Contract owner with administrative privileges
(define-constant contract-owner tx-sender)

;; Authorization and validation error codes
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-INVALID-PARAMS (err u102))
(define-constant ERR-FORBIDDEN (err u103))
(define-constant ERR-ALREADY-EXISTS (err u104))
(define-constant ERR-INSUFFICIENT-BALANCE (err u105))
(define-constant ERR-EXPIRED (err u106))
(define-constant ERR-INVALID-STATE (err u107))
(define-constant ERR-STRING-TOO-SHORT (err u108))
(define-constant ERR-OUT-OF-RANGE (err u109))

;; Auto-incrementing identifiers for unique records
(define-data-var flight-id-nonce uint u1)
(define-data-var airline-id-nonce uint u1)
(define-data-var listing-id-nonce uint u1)
(define-data-var period-id-nonce uint u1)
(define-data-var carbon-price-per-kg uint u50)

;; Registry of airline operators with operational metrics
(define-map airlines
    { id: uint }
    {
        name: (string-ascii 50),
        iata-code: (string-ascii 3),
        admin: principal,
        total-flights: uint,
        total-emissions: uint,
        eco-score: uint,
        is-active: bool
    }
)

;; Historical flight emission records with operational details
(define-map flight-records
    { id: uint }
    {
        airline-id: uint,
        flight-number: (string-ascii 10),
        departure: (string-ascii 4),
        arrival: (string-ascii 4),
        distance: uint,
        fuel-used: uint,
        passengers: uint,
        co2-output: uint,
        recorded-height: uint,
        is-verified: bool
    }
)

;; Employee access control for airline operations
(define-map authorized-staff
    { airline-id: uint, staff-address: principal }
    { has-access: bool }
)

;; Airline emission reduction commitments and targets
(define-map reduction-goals
    { airline-id: uint }
    {
        target-percent: uint,
        target-year: uint,
        baseline-year: uint,
        baseline-emissions: uint
    }
)

;; Carbon offset projects awaiting verification
(define-map offset-projects
    { airline-id: uint, year: uint }
    {
        offset-amount: uint,
        doc-hash: (buff 32),
        is-approved: bool
    }
)

;; Carbon credit marketplace listings
(define-map credit-listings
    { id: uint }
    {
        seller: principal,
        airline-id: uint,
        quantity: uint,
        unit-price: uint,
        expires-at: uint,
        is-active: bool,
        proof-hash: (buff 32)
    }
)

;; Airline carbon credit holdings
(define-map credit-balances
    { airline-id: uint }
    { balance: uint }
)

;; Regulatory compliance period definitions
(define-map compliance-periods
    { id: uint }
    {
        start-height: uint,
        end-height: uint,
        max-per-flight: uint,
        penalty-rate: uint
    }
)

;; Compliance assessment results per airline per period
(define-map compliance-records
    { airline-id: uint, period-id: uint }
    {
        total-emissions: uint,
        allowed-emissions: uint,
        excess-emissions: uint,
        penalty-paid: uint,
        credits-used: uint,
        status: (string-ascii 20)
    }
)

;; Validates string has minimum length
(define-private (is-valid-string (text (string-ascii 50)))
    (> (len text) u0)
)

;; Validates short string has minimum length
(define-private (is-valid-short-string (text (string-ascii 10)))
    (> (len text) u0)
)

;; Validates airport code format (1-4 characters)
(define-private (is-valid-airport-code (code (string-ascii 4)))
    (and (> (len code) u0) (<= (len code) u4))
)

;; Validates IATA airline code format (exactly 3 characters)
(define-private (is-valid-iata-code (code (string-ascii 3)))
    (is-eq (len code) u3)
)

;; Validates number is positive
(define-private (is-positive (value uint))
    (> value u0)
)

;; Validates percentage is between 0-100
(define-private (is-valid-percentage (percent uint))
    (<= percent u100)
)

;; Checks if airline ID exists in registry
(define-private (airline-exists (id uint))
    (and (> id u0) (< id (var-get airline-id-nonce)))
)

;; Checks if flight record exists
(define-private (flight-exists (id uint))
    (and (> id u0) (< id (var-get flight-id-nonce)))
)

;; Checks if marketplace listing exists
(define-private (listing-exists (id uint))
    (and (> id u0) (< id (var-get listing-id-nonce)))
)

;; Checks if compliance period exists
(define-private (period-exists (id uint))
    (and (> id u0) (< id (var-get period-id-nonce)))
)

;; Ensures principal is not contract owner
(define-private (is-not-owner (address principal))
    (not (is-eq address contract-owner))
)

;; Validates principal is legitimate address
(define-private (is-valid-principal (address principal))
    (not (is-eq address 'SP000000000000000000002Q6VF78))
)

;; Calculates CO2 emissions per passenger
(define-private (emissions-per-passenger (fuel uint) (passengers uint))
    (if (> passengers u0)
        (/ (* fuel u264) passengers)
        u0
    )
)

;; Calculates fuel efficiency in km per liter
(define-private (fuel-efficiency (distance uint) (fuel uint))
    (if (> fuel u0)
        (/ (* distance u100) fuel)
        u0
    )
)

;; Computes environmental performance score for airline
(define-private (compute-eco-score (id uint))
    (let (
        (airline (unwrap! (map-get? airlines {id: id}) u0))
        (flights (get total-flights airline))
        (emissions (get total-emissions airline))
    )
    (if (> flights u0)
        (let ((avg-emissions (/ emissions flights)))
            (if (<= avg-emissions u5000)
                (- u100 (/ avg-emissions u100))
                u0
            )
        )
        u50
    ))
)

;; Verifies caller has permission to act on behalf of airline
(define-private (has-airline-permission (id uint) (caller principal))
    (let ((airline (map-get? airlines {id: id})))
        (match airline
            data (or 
                (is-eq (get admin data) caller)
                (default-to false (get has-access (map-get? authorized-staff {airline-id: id, staff-address: caller})))
            )
            false
        )
    )
)

;; Retrieves complete airline information
(define-read-only (get-airline (id uint))
    (map-get? airlines {id: id})
)

;; Retrieves flight emission data
(define-read-only (get-flight (id uint))
    (map-get? flight-records {id: id})
)

;; Retrieves marketplace listing information
(define-read-only (get-listing (id uint))
    (map-get? credit-listings {id: id})
)

;; Retrieves airline's carbon credit balance
(define-read-only (get-credit-balance (id uint))
    (default-to u0 (get balance (map-get? credit-balances {airline-id: id})))
)

;; Retrieves compliance period configuration
(define-read-only (get-period (id uint))
    (map-get? compliance-periods {id: id})
)

;; Retrieves airline compliance assessment
(define-read-only (get-compliance (airline-id uint) (period-id uint))
    (map-get? compliance-records {airline-id: airline-id, period-id: period-id})
)

;; Retrieves airline sustainability targets
(define-read-only (get-reduction-goals (id uint))
    (map-get? reduction-goals {airline-id: id})
)

;; Retrieves offset project details
(define-read-only (get-offset-project (id uint) (year uint))
    (map-get? offset-projects {airline-id: id, year: year})
)

;; Returns total registered flights
(define-read-only (get-flight-count)
    (var-get flight-id-nonce)
)

;; Returns total registered airlines
(define-read-only (get-airline-count)
    (var-get airline-id-nonce)
)

;; Returns current carbon price per kilogram
(define-read-only (get-carbon-price)
    (var-get carbon-price-per-kg)
)

;; Estimates cost for given emission amount
(define-read-only (estimate-cost (emissions uint))
    (* emissions (var-get carbon-price-per-kg))
)

;; Retrieves comprehensive performance statistics for airline
(define-read-only (get-performance-stats (id uint))
    (let ((airline (map-get? airlines {id: id})))
        (match airline
            data (some {
                avg-emissions: (if (> (get total-flights data) u0)
                    (/ (get total-emissions data) (get total-flights data))
                    u0
                ),
                eco-score: (get eco-score data),
                flight-count: (get total-flights data),
                total-co2: (get total-emissions data)
            })
            none
        )
    )
)

;; Registers a new airline in the platform
(define-public (register-airline (airline-name (string-ascii 50)) (code (string-ascii 3)))
    (let ((new-id (var-get airline-id-nonce)))
        (asserts! (is-valid-string airline-name) ERR-STRING-TOO-SHORT)
        (asserts! (is-valid-iata-code code) ERR-STRING-TOO-SHORT)
        (asserts! (is-none (map-get? airlines {id: new-id})) ERR-ALREADY-EXISTS)
        
        (map-set airlines
            {id: new-id}
            {
                name: airline-name,
                iata-code: code,
                admin: tx-sender,
                total-flights: u0,
                total-emissions: u0,
                eco-score: u50,
                is-active: true
            }
        )
        (var-set airline-id-nonce (+ new-id u1))
        (ok new-id)
    )
)

;; Grants operational access to employee
(define-public (grant-access (id uint) (employee principal))
    (let ((airline (unwrap! (map-get? airlines {id: id}) ERR-NOT-FOUND)))
        (asserts! (airline-exists id) ERR-INVALID-PARAMS)
        (asserts! (is-valid-principal employee) ERR-INVALID-PARAMS)
        (asserts! (is-not-owner employee) ERR-INVALID-PARAMS)
        (asserts! (is-eq (get admin airline) tx-sender) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set authorized-staff
            {airline-id: id, staff-address: employee}
            {has-access: true}
        )
        (ok true)
    )
)

;; Revokes employee operational access
(define-public (revoke-access (id uint) (employee principal))
    (let ((airline (unwrap! (map-get? airlines {id: id}) ERR-NOT-FOUND)))
        (asserts! (airline-exists id) ERR-INVALID-PARAMS)
        (asserts! (is-valid-principal employee) ERR-INVALID-PARAMS)
        (asserts! (is-eq (get admin airline) tx-sender) ERR-UNAUTHORIZED-ACCESS)
        
        (map-delete authorized-staff {airline-id: id, staff-address: employee})
        (ok true)
    )
)

;; Deactivates airline in the system
(define-public (deactivate-airline (id uint))
    (let ((airline (unwrap! (map-get? airlines {id: id}) ERR-NOT-FOUND)))
        (asserts! (airline-exists id) ERR-INVALID-PARAMS)
        (asserts! (is-eq (get admin airline) tx-sender) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set airlines
            {id: id}
            (merge airline {is-active: false})
        )
        (ok true)
    )
)

;; Records emissions from completed flight
(define-public (record-flight 
    (id uint) 
    (flight-num (string-ascii 10))
    (from (string-ascii 4))
    (to (string-ascii 4))
    (dist uint)
    (fuel uint)
    (pax uint)
)
    (let (
        (new-id (var-get flight-id-nonce))
        (co2 (* fuel u264))
        (airline (unwrap! (map-get? airlines {id: id}) ERR-NOT-FOUND))
    )
        (asserts! (airline-exists id) ERR-INVALID-PARAMS)
        (asserts! (is-valid-short-string flight-num) ERR-STRING-TOO-SHORT)
        (asserts! (is-valid-airport-code from) ERR-STRING-TOO-SHORT)
        (asserts! (is-valid-airport-code to) ERR-STRING-TOO-SHORT)
        (asserts! (is-positive dist) ERR-OUT-OF-RANGE)
        (asserts! (is-positive fuel) ERR-OUT-OF-RANGE)
        (asserts! (is-positive pax) ERR-OUT-OF-RANGE)
        (asserts! (has-airline-permission id tx-sender) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set flight-records
            {id: new-id}
            {
                airline-id: id,
                flight-number: flight-num,
                departure: from,
                arrival: to,
                distance: dist,
                fuel-used: fuel,
                passengers: pax,
                co2-output: co2,
                recorded-height: block-height,
                is-verified: false
            }
        )
        
        (map-set airlines
            {id: id}
            (merge airline {
                total-flights: (+ (get total-flights airline) u1),
                total-emissions: (+ (get total-emissions airline) co2),
                eco-score: (compute-eco-score id)
            })
        )
        
        (var-set flight-id-nonce (+ new-id u1))
        (ok new-id)
    )
)

;; Verifies flight emission record
(define-public (verify-flight (id uint))
    (let ((flight (unwrap! (map-get? flight-records {id: id}) ERR-NOT-FOUND)))
        (asserts! (flight-exists id) ERR-INVALID-PARAMS)
        (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set flight-records
            {id: id}
            (merge flight {is-verified: true})
        )
        (ok true)
    )
)

;; Sets emission reduction targets for airline
(define-public (set-reduction-target 
    (id uint) 
    (percent uint) 
    (target-yr uint)
    (baseline-yr uint)
    (baseline uint)
)
    (begin
        (asserts! (airline-exists id) ERR-INVALID-PARAMS)
        (asserts! (is-valid-percentage percent) ERR-OUT-OF-RANGE)
        (asserts! (is-positive target-yr) ERR-OUT-OF-RANGE)
        (asserts! (is-positive baseline-yr) ERR-OUT-OF-RANGE)
        (asserts! (is-positive baseline) ERR-OUT-OF-RANGE)
        (asserts! (> target-yr baseline-yr) ERR-INVALID-PARAMS)
        (asserts! (has-airline-permission id tx-sender) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set reduction-goals
            {airline-id: id}
            {
                target-percent: percent,
                target-year: target-yr,
                baseline-year: baseline-yr,
                baseline-emissions: baseline
            }
        )
        (ok true)
    )
)

;; Submits carbon offset project for approval
(define-public (submit-offset-project 
    (id uint) 
    (year uint) 
    (amount uint) 
    (doc-hash (buff 32))
)
    (begin
        (asserts! (airline-exists id) ERR-INVALID-PARAMS)
        (asserts! (is-positive year) ERR-OUT-OF-RANGE)
        (asserts! (is-positive amount) ERR-OUT-OF-RANGE)
        (asserts! (> (len doc-hash) u0) ERR-INVALID-PARAMS)
        (asserts! (has-airline-permission id tx-sender) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set offset-projects
            {airline-id: id, year: year}
            {
                offset-amount: amount,
                doc-hash: doc-hash,
                is-approved: false
            }
        )
        (ok true)
    )
)

;; Approves carbon offset project
(define-public (approve-offset (id uint) (year uint))
    (let ((project (unwrap! (map-get? offset-projects {airline-id: id, year: year}) ERR-NOT-FOUND)))
        (asserts! (airline-exists id) ERR-INVALID-PARAMS)
        (asserts! (is-positive year) ERR-OUT-OF-RANGE)
        (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set offset-projects
            {airline-id: id, year: year}
            (merge project {is-approved: true})
        )
        (ok true)
    )
)

;; Creates carbon credit marketplace listing
(define-public (list-credits 
    (id uint) 
    (amount uint) 
    (price uint)
    (duration uint)
    (proof (buff 32))
)
    (let (
        (new-id (var-get listing-id-nonce))
        (balance (get-credit-balance id))
    )
        (asserts! (airline-exists id) ERR-INVALID-PARAMS)
        (asserts! (is-positive amount) ERR-OUT-OF-RANGE)
        (asserts! (is-positive price) ERR-OUT-OF-RANGE)
        (asserts! (is-positive duration) ERR-OUT-OF-RANGE)
        (asserts! (> (len proof) u0) ERR-INVALID-PARAMS)
        (asserts! (has-airline-permission id tx-sender) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (>= balance amount) ERR-INSUFFICIENT-BALANCE)
        
        (map-set credit-listings
            {id: new-id}
            {
                seller: tx-sender,
                airline-id: id,
                quantity: amount,
                unit-price: price,
                expires-at: (+ block-height duration),
                is-active: true,
                proof-hash: proof
            }
        )
        
        (map-set credit-balances
            {airline-id: id}
            {balance: (- balance amount)}
        )
        
        (var-set listing-id-nonce (+ new-id u1))
        (ok new-id)
    )
)

;; Purchases carbon credits from marketplace
(define-public (buy-credits (listing-id uint) (amount uint) (buyer-id uint))
    (let (
        (listing (unwrap! (map-get? credit-listings {id: listing-id}) ERR-NOT-FOUND))
        (cost (* amount (get unit-price listing)))
        (buyer-balance (get-credit-balance buyer-id))
    )
        (asserts! (listing-exists listing-id) ERR-INVALID-PARAMS)
        (asserts! (is-positive amount) ERR-OUT-OF-RANGE)
        (asserts! (airline-exists buyer-id) ERR-INVALID-PARAMS)
        (asserts! (has-airline-permission buyer-id tx-sender) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (get is-active listing) ERR-INVALID-PARAMS)
        (asserts! (< block-height (get expires-at listing)) ERR-EXPIRED)
        (asserts! (>= (get quantity listing) amount) ERR-INSUFFICIENT-BALANCE)
        
        (try! (stx-transfer? cost tx-sender (get seller listing)))
        
        (map-set credit-listings
            {id: listing-id}
            (merge listing {
                quantity: (- (get quantity listing) amount),
                is-active: (> (- (get quantity listing) amount) u0)
            })
        )
        
        (map-set credit-balances
            {airline-id: buyer-id}
            {balance: (+ buyer-balance amount)}
        )
        
        (ok true)
    )
)

;; Creates regulatory compliance period
(define-public (create-period 
    (duration uint)
    (limit uint)
    (penalty uint)
)
    (let ((new-id (var-get period-id-nonce)))
        (asserts! (is-positive duration) ERR-OUT-OF-RANGE)
        (asserts! (is-positive limit) ERR-OUT-OF-RANGE)
        (asserts! (is-positive penalty) ERR-OUT-OF-RANGE)
        (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
        
        (map-set compliance-periods
            {id: new-id}
            {
                start-height: block-height,
                end-height: (+ block-height duration),
                max-per-flight: limit,
                penalty-rate: penalty
            }
        )
        
        (var-set period-id-nonce (+ new-id u1))
        (ok new-id)
    )
)

;; Assesses airline compliance for period
(define-public (assess-compliance (airline-id uint) (period-id uint))
    (let (
        (period (unwrap! (map-get? compliance-periods {id: period-id}) ERR-NOT-FOUND))
        (airline (unwrap! (map-get? airlines {id: airline-id}) ERR-NOT-FOUND))
        (allowance (* (get total-flights airline) (get max-per-flight period)))
        (excess (if (> (get total-emissions airline) allowance)
            (- (get total-emissions airline) allowance)
            u0
        ))
        (penalty (* excess (get penalty-rate period)))
        (status (if (is-eq excess u0) "compliant" "non-compliant"))
    )
        (asserts! (airline-exists airline-id) ERR-INVALID-PARAMS)
        (asserts! (period-exists period-id) ERR-INVALID-PARAMS)
        
        (map-set compliance-records
            {airline-id: airline-id, period-id: period-id}
            {
                total-emissions: (get total-emissions airline),
                allowed-emissions: allowance,
                excess-emissions: excess,
                penalty-paid: u0,
                credits-used: u0,
                status: status
            }
        )
        
        (ok {
            excess: excess,
            penalty: penalty,
            status: status
        })
    )
)

;; Pays compliance penalty
(define-public (pay-penalty (airline-id uint) (period-id uint))
    (let (
        (record (unwrap! (map-get? compliance-records {airline-id: airline-id, period-id: period-id}) ERR-NOT-FOUND))
        (period (unwrap! (map-get? compliance-periods {id: period-id}) ERR-NOT-FOUND))
        (penalty (* (get excess-emissions record) (get penalty-rate period)))
    )
        (asserts! (airline-exists airline-id) ERR-INVALID-PARAMS)
        (asserts! (period-exists period-id) ERR-INVALID-PARAMS)
        (asserts! (has-airline-permission airline-id tx-sender) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (> (get excess-emissions record) u0) ERR-INVALID-STATE)
        
        (try! (stx-transfer? penalty tx-sender contract-owner))
        
        (map-set compliance-records
            {airline-id: airline-id, period-id: period-id}
            (merge record {
                penalty-paid: penalty,
                status: "compliant"
            })
        )
        
        (ok true)
    )
)

;; Uses carbon credits for compliance
(define-public (use-credits (airline-id uint) (period-id uint) (amount uint))
    (let (
        (record (unwrap! (map-get? compliance-records {airline-id: airline-id, period-id: period-id}) ERR-NOT-FOUND))
        (balance (get-credit-balance airline-id))
        (remaining (- (get excess-emissions record) amount))
    )
        (asserts! (airline-exists airline-id) ERR-INVALID-PARAMS)
        (asserts! (period-exists period-id) ERR-INVALID-PARAMS)
        (asserts! (is-positive amount) ERR-OUT-OF-RANGE)
        (asserts! (has-airline-permission airline-id tx-sender) ERR-UNAUTHORIZED-ACCESS)
        (asserts! (>= balance amount) ERR-INSUFFICIENT-BALANCE)
        (asserts! (<= amount (get excess-emissions record)) ERR-INVALID-PARAMS)
        
        (map-set credit-balances
            {airline-id: airline-id}
            {balance: (- balance amount)}
        )
        
        (map-set compliance-records
            {airline-id: airline-id, period-id: period-id}
            (merge record {
                excess-emissions: remaining,
                credits-used: (+ (get credits-used record) amount),
                status: (if (is-eq remaining u0) "compliant" "non-compliant")
            })
        )
        
        (ok true)
    )
)

;; Updates platform carbon pricing
(define-public (update-price (new-price uint))
    (begin
        (asserts! (is-positive new-price) ERR-OUT-OF-RANGE)
        (asserts! (is-eq tx-sender contract-owner) ERR-UNAUTHORIZED-ACCESS)
        (var-set carbon-price-per-kg new-price)
        (ok true)
    )
)