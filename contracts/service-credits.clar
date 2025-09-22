
;; title: service-credits
;; version: 1.0.0
;; summary: Skill-based service credit tracking and exchange system
;; description: This contract manages service credits earned and spent by community members
;;              for skill-based services, enabling a local currency system for knowledge exchange.

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u200))
(define-constant ERR_NOT_FOUND (err u201))
(define-constant ERR_INVALID_INPUT (err u202))
(define-constant ERR_INSUFFICIENT_CREDITS (err u203))
(define-constant ERR_INVALID_TRANSACTION (err u204))
(define-constant ERR_EXPIRED_CREDITS (err u205))
(define-constant INITIAL_CREDITS u100)
(define-constant CREDIT_EXPIRY_BLOCKS u52560) ;; ~1 year in blocks
(define-constant MAX_TRANSACTION_CREDITS u1000)

;; data vars
(define-data-var total-credits-issued uint u0)
(define-data-var total-credits-spent uint u0)
(define-data-var transaction-counter uint u0)
(define-data-var system-active bool true)
(define-data-var credit-multiplier uint u100) ;; Base 100%

;; data maps
(define-map credit-balances
    principal
    {
        available-credits: uint,
        earned-credits: uint,
        spent-credits: uint,
        pending-credits: uint,
        last-activity: uint,
        member-since: uint,
        reputation-bonus: uint,
        account-status: (string-ascii 20)
    }
)

(define-map credit-transactions
    uint
    {
        transaction-id: uint,
        from-address: principal,
        to-address: principal,
        amount: uint,
        transaction-type: (string-ascii 30),
        service-id: (optional uint),
        skill-id: (optional uint),
        description: (string-utf8 300),
        status: (string-ascii 20),
        timestamp: uint,
        expiry-block: uint,
        exchange-rate: uint
    }
)

(define-map service-bookings
    uint
    {
        booking-id: uint,
        provider: principal,
        consumer: principal,
        skill-id: uint,
        session-duration: uint,
        credit-cost: uint,
        status: (string-ascii 20),
        scheduled-block: uint,
        completion-block: (optional uint),
        rating: (optional uint),
        feedback: (optional (string-utf8 500))
    }
)

(define-map credit-escrow
    uint
    {
        transaction-id: uint,
        holder: principal,
        amount: uint,
        locked-until: uint,
        release-conditions: (string-ascii 50),
        status: (string-ascii 20)
    }
)

(define-map skill-credit-rates
    uint
    {
        skill-id: uint,
        base-rate: uint,
        difficulty-multiplier: uint,
        demand-multiplier: uint,
        experience-bonus: uint,
        updated-at: uint,
        rate-history: (list 10 uint)
    }
)

(define-map member-activity
    principal
    {
        total-sessions: uint,
        successful-sessions: uint,
        cancelled-sessions: uint,
        average-rating: uint,
        last-session: uint,
        preferred-skills: (list 10 uint),
        activity-streak: uint
    }
)

(define-map credit-pools
    (string-ascii 30)
    {
        pool-name: (string-ascii 30),
        total-credits: uint,
        allocated-credits: uint,
        pool-purpose: (string-utf8 200),
        access-requirements: (string-utf8 300),
        active: bool
    }
)

(define-map seasonal-bonuses
    uint
    {
        season-id: uint,
        bonus-type: (string-ascii 30),
        multiplier: uint,
        start-block: uint,
        end-block: uint,
        eligible-skills: (list 20 uint),
        max-bonus-per-member: uint
    }
)

;; public functions
(define-public (initialize-member-account)
    (let (
        (existing-account (map-get? credit-balances tx-sender))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (is-none existing-account) ERR_INVALID_INPUT)
        
        ;; Create new member account with initial credits
        (map-set credit-balances tx-sender {
            available-credits: INITIAL_CREDITS,
            earned-credits: u0,
            spent-credits: u0,
            pending-credits: u0,
            last-activity: block-height,
            member-since: block-height,
            reputation-bonus: u0,
            account-status: "active"
        })
        
        ;; Initialize activity tracking
        (map-set member-activity tx-sender {
            total-sessions: u0,
            successful-sessions: u0,
            cancelled-sessions: u0,
            average-rating: u0,
            last-session: u0,
            preferred-skills: (list),
            activity-streak: u0
        })
        
        ;; Update total issued credits
        (var-set total-credits-issued (+ (var-get total-credits-issued) INITIAL_CREDITS))
        
        (ok INITIAL_CREDITS)
    )
)

(define-public (earn-credits
    (amount uint)
    (service-id uint)
    (skill-id uint)
    (description (string-utf8 300))
)
    (let (
        (recipient-account (unwrap! (map-get? credit-balances tx-sender) ERR_NOT_FOUND))
        (transaction-id (+ (var-get transaction-counter) u1))
        (adjusted-amount (calculate-credit-bonus amount skill-id))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (and (> amount u0) (<= amount MAX_TRANSACTION_CREDITS)) ERR_INVALID_INPUT)
        
        ;; Create transaction record
        (map-set credit-transactions transaction-id {
            transaction-id: transaction-id,
            from-address: (as-contract tx-sender),
            to-address: tx-sender,
            amount: adjusted-amount,
            transaction-type: "earned",
            service-id: (some service-id),
            skill-id: (some skill-id),
            description: description,
            status: "completed",
            timestamp: block-height,
            expiry-block: (+ block-height CREDIT_EXPIRY_BLOCKS),
            exchange-rate: (var-get credit-multiplier)
        })
        
        ;; Update recipient account
        (map-set credit-balances tx-sender (merge recipient-account {
            available-credits: (+ (get available-credits recipient-account) adjusted-amount),
            earned-credits: (+ (get earned-credits recipient-account) adjusted-amount),
            last-activity: block-height
        }))
        
        ;; Update totals
        (var-set total-credits-issued (+ (var-get total-credits-issued) adjusted-amount))
        (var-set transaction-counter transaction-id)
        
        ;; Update activity
        (update-member-activity tx-sender "earned" skill-id)
        
        (ok transaction-id)
    )
)

(define-public (spend-credits
    (recipient principal)
    (amount uint)
    (service-id uint)
    (skill-id uint)
    (description (string-utf8 300))
)
    (let (
        (sender-account (unwrap! (map-get? credit-balances tx-sender) ERR_NOT_FOUND))
        (recipient-account (unwrap! (map-get? credit-balances recipient) ERR_NOT_FOUND))
        (transaction-id (+ (var-get transaction-counter) u1))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (and (> amount u0) (<= amount MAX_TRANSACTION_CREDITS)) ERR_INVALID_INPUT)
        (asserts! (>= (get available-credits sender-account) amount) ERR_INSUFFICIENT_CREDITS)
        (asserts! (is-eq (get account-status sender-account) "active") ERR_UNAUTHORIZED)
        
        ;; Create transaction record
        (map-set credit-transactions transaction-id {
            transaction-id: transaction-id,
            from-address: tx-sender,
            to-address: recipient,
            amount: amount,
            transaction-type: "spent",
            service-id: (some service-id),
            skill-id: (some skill-id),
            description: description,
            status: "completed",
            timestamp: block-height,
            expiry-block: (+ block-height CREDIT_EXPIRY_BLOCKS),
            exchange-rate: (var-get credit-multiplier)
        })
        
        ;; Update sender account
        (map-set credit-balances tx-sender (merge sender-account {
            available-credits: (- (get available-credits sender-account) amount),
            spent-credits: (+ (get spent-credits sender-account) amount),
            last-activity: block-height
        }))
        
        ;; Update recipient account
        (map-set credit-balances recipient (merge recipient-account {
            available-credits: (+ (get available-credits recipient-account) amount),
            earned-credits: (+ (get earned-credits recipient-account) amount),
            last-activity: block-height
        }))
        
        ;; Update totals
        (var-set total-credits-spent (+ (var-get total-credits-spent) amount))
        (var-set transaction-counter transaction-id)
        
        ;; Update activity
        (update-member-activity tx-sender "spent" skill-id)
        (update-member-activity recipient "earned" skill-id)
        
        (ok transaction-id)
    )
)

(define-public (book-service
    (provider principal)
    (skill-id uint)
    (session-duration uint)
    (scheduled-block uint)
)
    (let (
        (consumer-account (unwrap! (map-get? credit-balances tx-sender) ERR_NOT_FOUND))
        (provider-account (unwrap! (map-get? credit-balances provider) ERR_NOT_FOUND))
        (skill-rate (default-to {skill-id: skill-id, base-rate: u50, difficulty-multiplier: u100, demand-multiplier: u100, experience-bonus: u0, updated-at: block-height, rate-history: (list)} (map-get? skill-credit-rates skill-id)))
        (credit-cost (calculate-service-cost skill-id session-duration))
        (booking-id (+ (var-get transaction-counter) u1))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (> session-duration u0) ERR_INVALID_INPUT)
        (asserts! (> scheduled-block block-height) ERR_INVALID_INPUT)
        (asserts! (>= (get available-credits consumer-account) credit-cost) ERR_INSUFFICIENT_CREDITS)
        (asserts! (not (is-eq tx-sender provider)) ERR_INVALID_INPUT)
        
        ;; Lock credits in escrow
        (map-set credit-escrow booking-id {
            transaction-id: booking-id,
            holder: tx-sender,
            amount: credit-cost,
            locked-until: scheduled-block,
            release-conditions: "service-completion",
            status: "locked"
        })
        
        ;; Create booking
        (map-set service-bookings booking-id {
            booking-id: booking-id,
            provider: provider,
            consumer: tx-sender,
            skill-id: skill-id,
            session-duration: session-duration,
            credit-cost: credit-cost,
            status: "scheduled",
            scheduled-block: scheduled-block,
            completion-block: none,
            rating: none,
            feedback: none
        })
        
        ;; Update consumer account (lock credits)
        (map-set credit-balances tx-sender (merge consumer-account {
            available-credits: (- (get available-credits consumer-account) credit-cost),
            pending-credits: (+ (get pending-credits consumer-account) credit-cost),
            last-activity: block-height
        }))
        
        (var-set transaction-counter booking-id)
        
        (ok booking-id)
    )
)

(define-public (complete-service
    (booking-id uint)
    (rating uint)
    (feedback (optional (string-utf8 500)))
)
    (let (
        (booking (unwrap! (map-get? service-bookings booking-id) ERR_NOT_FOUND))
        (escrow (unwrap! (map-get? credit-escrow booking-id) ERR_NOT_FOUND))
        (provider-account (unwrap! (map-get? credit-balances (get provider booking)) ERR_NOT_FOUND))
        (consumer-account (unwrap! (map-get? credit-balances (get consumer booking)) ERR_NOT_FOUND))
    )
        (asserts! (or (is-eq tx-sender (get provider booking)) 
                      (is-eq tx-sender (get consumer booking))) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status booking) "scheduled") ERR_INVALID_TRANSACTION)
        (asserts! (and (>= rating u1) (<= rating u5)) ERR_INVALID_INPUT)
        (asserts! (>= block-height (get scheduled-block booking)) ERR_INVALID_TRANSACTION)
        
        ;; Update booking
        (map-set service-bookings booking-id (merge booking {
            status: "completed",
            completion-block: (some block-height),
            rating: (some rating),
            feedback: feedback
        }))
        
        ;; Release credits from escrow to provider
        (map-set credit-escrow booking-id (merge escrow {
            status: "released"
        }))
        
        ;; Update provider account
        (map-set credit-balances (get provider booking) (merge provider-account {
            available-credits: (+ (get available-credits provider-account) (get credit-cost booking)),
            earned-credits: (+ (get earned-credits provider-account) (get credit-cost booking)),
            last-activity: block-height
        }))
        
        ;; Update consumer account
        (map-set credit-balances (get consumer booking) (merge consumer-account {
            pending-credits: (- (get pending-credits consumer-account) (get credit-cost booking)),
            spent-credits: (+ (get spent-credits consumer-account) (get credit-cost booking)),
            last-activity: block-height
        }))
        
        ;; Update activity tracking
        (update-member-activity (get provider booking) "completed" (get skill-id booking))
        (update-member-activity (get consumer booking) "completed" (get skill-id booking))
        
        (ok true)
    )
)

(define-public (cancel-service
    (booking-id uint)
    (reason (string-utf8 200))
)
    (let (
        (booking (unwrap! (map-get? service-bookings booking-id) ERR_NOT_FOUND))
        (escrow (unwrap! (map-get? credit-escrow booking-id) ERR_NOT_FOUND))
        (consumer-account (unwrap! (map-get? credit-balances (get consumer booking)) ERR_NOT_FOUND))
    )
        (asserts! (or (is-eq tx-sender (get provider booking))
                      (is-eq tx-sender (get consumer booking))
                      (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get status booking) "scheduled") ERR_INVALID_TRANSACTION)
        
        ;; Update booking
        (map-set service-bookings booking-id (merge booking {
            status: "cancelled"
        }))
        
        ;; Release credits back to consumer
        (map-set credit-escrow booking-id (merge escrow {
            status: "refunded"
        }))
        
        ;; Update consumer account (unlock credits)
        (map-set credit-balances (get consumer booking) (merge consumer-account {
            available-credits: (+ (get available-credits consumer-account) (get credit-cost booking)),
            pending-credits: (- (get pending-credits consumer-account) (get credit-cost booking)),
            last-activity: block-height
        }))
        
        ;; Update activity tracking
        (update-member-activity (get provider booking) "cancelled" (get skill-id booking))
        (update-member-activity (get consumer booking) "cancelled" (get skill-id booking))
        
        (ok true)
    )
)

(define-public (set-skill-credit-rate
    (skill-id uint)
    (base-rate uint)
    (difficulty-multiplier uint)
    (demand-multiplier uint)
)
    (let (
        (existing-rate (map-get? skill-credit-rates skill-id))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (and (> base-rate u0) (<= base-rate u500)) ERR_INVALID_INPUT)
        
(match existing-rate
            current-rate
                (map-set skill-credit-rates skill-id (merge current-rate {
                    base-rate: base-rate,
                    difficulty-multiplier: difficulty-multiplier,
                    demand-multiplier: demand-multiplier,
                    updated-at: block-height,
                    rate-history: (list base-rate)
                }))
            (map-set skill-credit-rates skill-id {
                skill-id: skill-id,
                base-rate: base-rate,
                difficulty-multiplier: difficulty-multiplier,
                demand-multiplier: demand-multiplier,
                experience-bonus: u0,
                updated-at: block-height,
                rate-history: (list base-rate)
            })
        )
        
        (ok true)
    )
)

(define-public (adjust-credit-multiplier
    (new-multiplier uint)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (and (>= new-multiplier u50) (<= new-multiplier u200)) ERR_INVALID_INPUT)
        
        (var-set credit-multiplier new-multiplier)
        
        (ok true)
    )
)

;; read only functions
(define-read-only (get-credit-balance (address principal))
    (map-get? credit-balances address)
)

(define-read-only (get-transaction (transaction-id uint))
    (map-get? credit-transactions transaction-id)
)

(define-read-only (get-service-booking (booking-id uint))
    (map-get? service-bookings booking-id)
)

(define-read-only (get-escrow-status (transaction-id uint))
    (map-get? credit-escrow transaction-id)
)

(define-read-only (get-skill-credit-rate (skill-id uint))
    (map-get? skill-credit-rates skill-id)
)

(define-read-only (get-member-activity (address principal))
    (map-get? member-activity address)
)

(define-read-only (get-total-credits-issued)
    (var-get total-credits-issued)
)

(define-read-only (get-total-credits-spent)
    (var-get total-credits-spent)
)

(define-read-only (get-credit-multiplier)
    (var-get credit-multiplier)
)

(define-read-only (calculate-service-cost (skill-id uint) (duration uint))
    (let (
        (rate-info (default-to 
            {skill-id: skill-id, base-rate: u50, difficulty-multiplier: u100, demand-multiplier: u100, experience-bonus: u0, updated-at: block-height, rate-history: (list)}
            (map-get? skill-credit-rates skill-id)
        ))
        (base-cost (* (get base-rate rate-info) duration))
        (difficulty-adjusted (/ (* base-cost (get difficulty-multiplier rate-info)) u100))
        (demand-adjusted (/ (* difficulty-adjusted (get demand-multiplier rate-info)) u100))
    )
        (+ demand-adjusted (get experience-bonus rate-info))
    )
)

(define-read-only (get-account-summary (address principal))
    (let (
        (balance (map-get? credit-balances address))
        (activity (map-get? member-activity address))
    )
        {
            balance: balance,
            activity: activity
        }
    )
)

;; private functions
(define-private (calculate-credit-bonus (base-amount uint) (skill-id uint))
    (let (
        (multiplier (var-get credit-multiplier))
        (rate-info (map-get? skill-credit-rates skill-id))
    )
        (match rate-info
            rate-data
                (let (
                    (experience-bonus (get experience-bonus rate-data))
                    (adjusted-amount (/ (* base-amount multiplier) u100))
                )
                    (+ adjusted-amount experience-bonus)
                )
            base-amount
        )
    )
)

(define-private (update-member-activity (member principal) (activity-type (string-ascii 20)) (skill-id uint))
    (let (
        (current-activity (default-to 
            {total-sessions: u0, successful-sessions: u0, cancelled-sessions: u0, average-rating: u0, last-session: u0, preferred-skills: (list), activity-streak: u0}
            (map-get? member-activity member)
        ))
    )
        (if (is-eq activity-type "completed")
            (map-set member-activity member (merge current-activity {
                total-sessions: (+ (get total-sessions current-activity) u1),
                successful-sessions: (+ (get successful-sessions current-activity) u1),
                last-session: block-height,
                activity-streak: (+ (get activity-streak current-activity) u1)
            }))
            (if (is-eq activity-type "cancelled")
                (map-set member-activity member (merge current-activity {
                    total-sessions: (+ (get total-sessions current-activity) u1),
                    cancelled-sessions: (+ (get cancelled-sessions current-activity) u1),
                    last-session: block-height,
                    activity-streak: u0
                }))
                (map-set member-activity member (merge current-activity {
                    last-session: block-height
                }))
            )
        )
    )
)

