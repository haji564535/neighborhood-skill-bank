
;; title: skill-inventory
;; version: 1.0.0
;; summary: Community skill inventory and expertise management system
;; description: This contract manages the comprehensive inventory of available skills and expertise
;;              within the community, including provider registration, skill cataloging, and matching.

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_INVALID_INPUT (err u102))
(define-constant ERR_ALREADY_EXISTS (err u103))
(define-constant ERR_INSUFFICIENT_CAPACITY (err u104))
(define-constant MIN_SKILL_DESCRIPTION_LENGTH u10)
(define-constant MAX_SKILLS_PER_PROVIDER u50)

;; data vars
(define-data-var skill-counter uint u0)
(define-data-var provider-counter uint u0)
(define-data-var category-counter uint u0)
(define-data-var system-active bool true)

;; data maps
(define-map skill-providers
    principal
    {
        provider-id: uint,
        name: (string-utf8 100),
        bio: (string-utf8 500),
        contact-info: (string-utf8 200),
        location: (string-utf8 150),
        availability: (string-utf8 200),
        total-skills: uint,
        rating: uint,
        reviews-count: uint,
        verified: bool,
        created-at: uint,
        last-active: uint
    }
)

(define-map skills
    uint
    {
        skill-id: uint,
        provider: principal,
        title: (string-utf8 200),
        category: (string-ascii 50),
        description: (string-utf8 1000),
        proficiency-level: (string-ascii 20),
        years-experience: uint,
        certifications: (list 10 (string-utf8 100)),
        teaching-methods: (list 5 (string-ascii 30)),
        prerequisites: (optional (string-utf8 300)),
        max-students: uint,
        session-duration: uint,
        price-per-session: uint,
        equipment-needed: (optional (string-utf8 200)),
        status: (string-ascii 20),
        created-at: uint,
        bookings-count: uint,
        average-rating: uint
    }
)

(define-map skill-categories
    (string-ascii 50)
    {
        category-name: (string-ascii 50),
        description: (string-utf8 300),
        skill-count: uint,
        active: bool
    }
)

(define-map provider-skills
    principal
    (list 50 uint)
)

(define-map category-skills
    (string-ascii 50)
    (list 100 uint)
)

(define-map skill-endorsements
    uint
    (list 20 principal)
)

(define-map skill-ratings
    { skill-id: uint, rater: principal }
    {
        rating: uint,
        review: (optional (string-utf8 500)),
        timestamp: uint
    }
)

(define-map provider-expertise-areas
    principal
    (list 10 (string-ascii 50))
)

(define-map skill-requests
    uint
    {
        requester: principal,
        skill-category: (string-ascii 50),
        description: (string-utf8 500),
        preferred-level: (string-ascii 20),
        max-budget: uint,
        preferred-location: (optional (string-utf8 150)),
        timeline: (string-utf8 100),
        status: (string-ascii 20),
        created-at: uint,
        matched-skills: (list 10 uint)
    }
)

(define-map provider-availability
    principal
    {
        schedule: (string-utf8 300),
        capacity: uint,
        current-bookings: uint,
        last-updated: uint
    }
)

;; public functions
(define-public (register-provider
    (name (string-utf8 100))
    (bio (string-utf8 500))
    (contact-info (string-utf8 200))
    (location (string-utf8 150))
    (availability (string-utf8 200))
)
    (let (
        (provider-id (+ (var-get provider-counter) u1))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (is-none (map-get? skill-providers tx-sender)) ERR_ALREADY_EXISTS)
        (asserts! (>= (len name) u2) ERR_INVALID_INPUT)
        (asserts! (>= (len bio) u10) ERR_INVALID_INPUT)
        
        (map-set skill-providers tx-sender {
            provider-id: provider-id,
            name: name,
            bio: bio,
            contact-info: contact-info,
            location: location,
            availability: availability,
            total-skills: u0,
            rating: u0,
            reviews-count: u0,
            verified: false,
            created-at: block-height,
            last-active: block-height
        })
        
        (var-set provider-counter provider-id)
        
        (ok provider-id)
    )
)

(define-public (register-skill
    (title (string-utf8 200))
    (category (string-ascii 50))
    (description (string-utf8 1000))
    (proficiency-level (string-ascii 20))
    (years-experience uint)
    (certifications (list 10 (string-utf8 100)))
    (teaching-methods (list 5 (string-ascii 30)))
    (prerequisites (optional (string-utf8 300)))
    (max-students uint)
    (session-duration uint)
    (price-per-session uint)
    (equipment-needed (optional (string-utf8 200)))
)
    (let (
        (skill-id (+ (var-get skill-counter) u1))
        (provider (unwrap! (map-get? skill-providers tx-sender) ERR_NOT_FOUND))
        (current-skills (default-to (list) (map-get? provider-skills tx-sender)))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (>= (len title) u5) ERR_INVALID_INPUT)
        (asserts! (>= (len description) MIN_SKILL_DESCRIPTION_LENGTH) ERR_INVALID_INPUT)
        (asserts! (> max-students u0) ERR_INVALID_INPUT)
        (asserts! (> session-duration u0) ERR_INVALID_INPUT)
        (asserts! (<= (len current-skills) MAX_SKILLS_PER_PROVIDER) ERR_INSUFFICIENT_CAPACITY)
        
        ;; Create skill record
        (map-set skills skill-id {
            skill-id: skill-id,
            provider: tx-sender,
            title: title,
            category: category,
            description: description,
            proficiency-level: proficiency-level,
            years-experience: years-experience,
            certifications: certifications,
            teaching-methods: teaching-methods,
            prerequisites: prerequisites,
            max-students: max-students,
            session-duration: session-duration,
            price-per-session: price-per-session,
            equipment-needed: equipment-needed,
            status: "active",
            created-at: block-height,
            bookings-count: u0,
            average-rating: u0
        })
        
        ;; Update provider skills list
        (map-set provider-skills tx-sender 
            (unwrap! (as-max-len? (append current-skills skill-id) u50) ERR_INSUFFICIENT_CAPACITY))
        
        ;; Update provider total skills
        (map-set skill-providers tx-sender (merge provider {
            total-skills: (+ (get total-skills provider) u1),
            last-active: block-height
        }))
        
        ;; Update category skills if category exists
        (match (map-get? skill-categories category)
            category-info 
                (let (
                    (category-skill-list (default-to (list) (map-get? category-skills category)))
                )
                    (map-set category-skills category 
                        (unwrap! (as-max-len? (append category-skill-list skill-id) u100) ERR_INSUFFICIENT_CAPACITY))
                    (map-set skill-categories category (merge category-info {
                        skill-count: (+ (get skill-count category-info) u1)
                    }))
                )
            ;; Category doesn't exist, create it
            (begin
                (map-set skill-categories category {
                    category-name: category,
                    description: u"Auto-created category",
                    skill-count: u1,
                    active: true
                })
                (map-set category-skills category (list skill-id))
            )
        )
        
        (var-set skill-counter skill-id)
        
        (ok skill-id)
    )
)

(define-public (endorse-skill
    (skill-id uint)
)
    (let (
        (skill (unwrap! (map-get? skills skill-id) ERR_NOT_FOUND))
        (current-endorsements (default-to (list) (map-get? skill-endorsements skill-id)))
    )
        (asserts! (not (is-eq tx-sender (get provider skill))) ERR_UNAUTHORIZED)
        (asserts! (is-none (index-of current-endorsements tx-sender)) ERR_ALREADY_EXISTS)
        
        (map-set skill-endorsements skill-id 
            (unwrap! (as-max-len? (append current-endorsements tx-sender) u20) ERR_INSUFFICIENT_CAPACITY))
        
        (ok true)
    )
)

(define-public (rate-skill
    (skill-id uint)
    (rating uint)
    (review (optional (string-utf8 500)))
)
    (let (
        (skill (unwrap! (map-get? skills skill-id) ERR_NOT_FOUND))
    )
        (asserts! (and (>= rating u1) (<= rating u5)) ERR_INVALID_INPUT)
        (asserts! (not (is-eq tx-sender (get provider skill))) ERR_UNAUTHORIZED)
        
        (map-set skill-ratings { skill-id: skill-id, rater: tx-sender } {
            rating: rating,
            review: review,
            timestamp: block-height
        })
        
        ;; Update skill average rating (simplified)
        (let (
            (current-bookings (get bookings-count skill))
            (current-rating (get average-rating skill))
            (new-average (if (is-eq current-bookings u0)
                            rating
                            (/ (+ (* current-rating current-bookings) rating) (+ current-bookings u1))
                        ))
        )
            (map-set skills skill-id (merge skill {
                average-rating: new-average
            }))
        )
        
        (ok true)
    )
)

(define-public (create-skill-request
    (skill-category (string-ascii 50))
    (description (string-utf8 500))
    (preferred-level (string-ascii 20))
    (max-budget uint)
    (preferred-location (optional (string-utf8 150)))
    (timeline (string-utf8 100))
)
    (let (
        (request-id (+ (var-get skill-counter) u1))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (>= (len description) u10) ERR_INVALID_INPUT)
        
        (map-set skill-requests request-id {
            requester: tx-sender,
            skill-category: skill-category,
            description: description,
            preferred-level: preferred-level,
            max-budget: max-budget,
            preferred-location: preferred-location,
            timeline: timeline,
            status: "active",
            created-at: block-height,
            matched-skills: (list)
        })
        
        (ok request-id)
    )
)

(define-public (update-skill-status
    (skill-id uint)
    (new-status (string-ascii 20))
)
    (let (
        (skill (unwrap! (map-get? skills skill-id) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender (get provider skill)) ERR_UNAUTHORIZED)
        
        (map-set skills skill-id (merge skill {
            status: new-status
        }))
        
        (ok true)
    )
)

(define-public (update-provider-info
    (name (string-utf8 100))
    (bio (string-utf8 500))
    (contact-info (string-utf8 200))
    (location (string-utf8 150))
    (availability (string-utf8 200))
)
    (let (
        (provider (unwrap! (map-get? skill-providers tx-sender) ERR_NOT_FOUND))
    )
        (map-set skill-providers tx-sender (merge provider {
            name: name,
            bio: bio,
            contact-info: contact-info,
            location: location,
            availability: availability,
            last-active: block-height
        }))
        
        (ok true)
    )
)

(define-public (verify-provider
    (provider-address principal)
)
    (let (
        (provider (unwrap! (map-get? skill-providers provider-address) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        
        (map-set skill-providers provider-address (merge provider {
            verified: true
        }))
        
        (ok true)
    )
)

(define-public (toggle-system
    (active bool)
)
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (var-set system-active active)
        (ok true)
    )
)

;; read only functions
(define-read-only (get-provider (provider-address principal))
    (map-get? skill-providers provider-address)
)

(define-read-only (get-skill (skill-id uint))
    (map-get? skills skill-id)
)

(define-read-only (get-skill-category (category (string-ascii 50)))
    (map-get? skill-categories category)
)

(define-read-only (get-provider-skills (provider-address principal))
    (map-get? provider-skills provider-address)
)

(define-read-only (get-category-skills (category (string-ascii 50)))
    (map-get? category-skills category)
)

(define-read-only (get-skill-endorsements (skill-id uint))
    (map-get? skill-endorsements skill-id)
)

(define-read-only (get-skill-rating (skill-id uint) (rater principal))
    (map-get? skill-ratings { skill-id: skill-id, rater: rater })
)

(define-read-only (get-skill-request (request-id uint))
    (map-get? skill-requests request-id)
)

(define-read-only (get-provider-availability (provider-address principal))
    (map-get? provider-availability provider-address)
)

(define-read-only (get-total-skills)
    (var-get skill-counter)
)

(define-read-only (get-total-providers)
    (var-get provider-counter)
)

(define-read-only (get-system-status)
    (var-get system-active)
)

(define-read-only (search-skills-by-category (category (string-ascii 50)))
    ;; Simplified implementation - returns category skills
    (default-to (list) (map-get? category-skills category))
)

(define-read-only (get-top-rated-skills (limit uint))
    ;; Simplified implementation - returns empty list
    (list)
)

;; private functions
;; Simplified helper functions to avoid interdependency issues

(define-private (update-provider-rating (provider-address principal) (new-rating uint))
    (let (
        (provider (unwrap! (map-get? skill-providers provider-address) false))
        (current-reviews (get reviews-count provider))
        (current-rating (get rating provider))
        (new-average (if (is-eq current-reviews u0)
                        new-rating
                        (/ (+ (* current-rating current-reviews) new-rating) (+ current-reviews u1))
                    ))
    )
        (map-set skill-providers provider-address (merge provider {
            rating: new-average,
            reviews-count: (+ current-reviews u1)
        }))
        true
    )
)

