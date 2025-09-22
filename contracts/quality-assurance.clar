
;; title: quality-assurance
;; version: 1.0.0
;; summary: Community skill bank quality assurance and integrity system
;; description: This contract ensures service quality and maintains skill bank integrity
;;              through verification, monitoring, and community-driven quality control.

;; traits
;;

;; token definitions
;;

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u300))
(define-constant ERR_NOT_FOUND (err u301))
(define-constant ERR_INVALID_INPUT (err u302))
(define-constant ERR_ALREADY_VERIFIED (err u303))
(define-constant ERR_INSUFFICIENT_EVIDENCE (err u304))
(define-constant ERR_VERIFICATION_FAILED (err u305))
(define-constant MIN_VERIFICATION_SCORE u70)
(define-constant MAX_QUALITY_ASSESSORS u20)
(define-constant QUALITY_REVIEW_PERIOD u1440) ;; ~24 hours

;; data vars
(define-data-var verification-counter uint u0)
(define-data-var quality-report-counter uint u0)
(define-data-var assessor-counter uint u0)
(define-data-var system-active bool true)

;; data maps
(define-map quality-assessors
    principal
    {
        assessor-id: uint,
        name: (string-utf8 100),
        expertise-areas: (list 10 (string-ascii 50)),
        verification-count: uint,
        accuracy-score: uint,
        active: bool,
        certified: bool,
        registration-date: uint,
        last-activity: uint,
        specialization-level: (string-ascii 20)
    }
)

(define-map skill-verifications
    uint
    {
        verification-id: uint,
        skill-id: uint,
        provider: principal,
        assessor: principal,
        verification-type: (string-ascii 30),
        evidence-submitted: (list 5 (string-utf8 200)),
        verification-score: uint,
        assessment-notes: (string-utf8 1000),
        verification-date: uint,
        status: (string-ascii 20),
        validity-period: uint,
        community-endorsed: bool
    }
)

(define-map quality-reports
    uint
    {
        report-id: uint,
        skill-id: uint,
        service-id: uint,
        reporter: principal,
        provider: principal,
        report-type: (string-ascii 30),
        quality-issues: (list 5 (string-utf8 200)),
        severity: (string-ascii 20),
        evidence: (optional (string-utf8 500)),
        report-date: uint,
        investigation-status: (string-ascii 20),
        resolution: (optional (string-utf8 500)),
        resolved-date: (optional uint)
    }
)

(define-map provider-quality-scores
    principal
    {
        overall-score: uint,
        skill-accuracy: uint,
        service-delivery: uint,
        communication: uint,
        professionalism: uint,
        total-reviews: uint,
        verified-skills: uint,
        quality-violations: uint,
        improvement-trend: (string-ascii 20),
        last-updated: uint
    }
)

(define-map community-endorsements
    { skill-id: uint, endorser: principal }
    {
        endorsement-type: (string-ascii 30),
        endorsement-text: (string-utf8 300),
        credibility-weight: uint,
        timestamp: uint,
        verified: bool
    }
)

(define-map quality-standards
    (string-ascii 50)
    {
        category: (string-ascii 50),
        minimum-score: uint,
        required-evidence: (list 5 (string-ascii 50)),
        verification-frequency: uint,
        assessor-requirements: (string-utf8 200),
        active: bool
    }
)

(define-map skill-audits
    uint
    {
        audit-id: uint,
        skill-id: uint,
        provider: principal,
        audit-type: (string-ascii 30),
        auditor: principal,
        audit-criteria: (list 10 (string-ascii 100)),
        findings: (list 10 (string-utf8 200)),
        compliance-score: uint,
        recommendations: (string-utf8 500),
        audit-date: uint,
        follow-up-required: bool
    }
)

(define-map improvement-plans
    { provider: principal, skill-id: uint }
    {
        plan-id: uint,
        improvement-areas: (list 5 (string-ascii 100)),
        target-metrics: (list 5 uint),
        timeline: uint,
        resources-needed: (string-utf8 300),
        progress-milestones: (list 5 (string-ascii 100)),
        status: (string-ascii 20),
        created-date: uint,
        target-completion: uint
    }
)

;; public functions
(define-public (register-quality-assessor
    (name (string-utf8 100))
    (expertise-areas (list 10 (string-ascii 50)))
    (specialization-level (string-ascii 20))
)
    (let (
        (assessor-id (+ (var-get assessor-counter) u1))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (is-none (map-get? quality-assessors tx-sender)) ERR_INVALID_INPUT)
        (asserts! (>= (len name) u3) ERR_INVALID_INPUT)
        (asserts! (> (len expertise-areas) u0) ERR_INVALID_INPUT)
        
        (map-set quality-assessors tx-sender {
            assessor-id: assessor-id,
            name: name,
            expertise-areas: expertise-areas,
            verification-count: u0,
            accuracy-score: u100,
            active: true,
            certified: false,
            registration-date: block-height,
            last-activity: block-height,
            specialization-level: specialization-level
        })
        
        (var-set assessor-counter assessor-id)
        
        (ok assessor-id)
    )
)

(define-public (verify-skill
    (skill-id uint)
    (verification-type (string-ascii 30))
    (evidence-submitted (list 5 (string-utf8 200)))
    (assessment-notes (string-utf8 1000))
    (verification-score uint)
)
    (let (
        (verification-id (+ (var-get verification-counter) u1))
        (assessor (unwrap! (map-get? quality-assessors tx-sender) ERR_UNAUTHORIZED))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (get active assessor) ERR_UNAUTHORIZED)
        (asserts! (and (>= verification-score u0) (<= verification-score u100)) ERR_INVALID_INPUT)
        (asserts! (> (len evidence-submitted) u0) ERR_INSUFFICIENT_EVIDENCE)
        (asserts! (>= (len assessment-notes) u20) ERR_INVALID_INPUT)
        
        ;; Create verification record
        (map-set skill-verifications verification-id {
            verification-id: verification-id,
            skill-id: skill-id,
            provider: tx-sender, ;; This would normally come from skill lookup
            assessor: tx-sender,
            verification-type: verification-type,
            evidence-submitted: evidence-submitted,
            verification-score: verification-score,
            assessment-notes: assessment-notes,
            verification-date: block-height,
            status: (if (>= verification-score MIN_VERIFICATION_SCORE) "verified" "needs-improvement"),
            validity-period: (+ block-height u52560), ;; 1 year validity
            community-endorsed: false
        })
        
        ;; Update assessor stats
        (map-set quality-assessors tx-sender (merge assessor {
            verification-count: (+ (get verification-count assessor) u1),
            last-activity: block-height
        }))
        
        (var-set verification-counter verification-id)
        
        (ok verification-id)
    )
)

(define-public (submit-quality-report
    (skill-id uint)
    (service-id uint)
    (provider principal)
    (report-type (string-ascii 30))
    (quality-issues (list 5 (string-utf8 200)))
    (severity (string-ascii 20))
    (evidence (optional (string-utf8 500)))
)
    (let (
        (report-id (+ (var-get quality-report-counter) u1))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (> (len quality-issues) u0) ERR_INVALID_INPUT)
        (asserts! (not (is-eq tx-sender provider)) ERR_INVALID_INPUT)
        
        (map-set quality-reports report-id {
            report-id: report-id,
            skill-id: skill-id,
            service-id: service-id,
            reporter: tx-sender,
            provider: provider,
            report-type: report-type,
            quality-issues: quality-issues,
            severity: severity,
            evidence: evidence,
            report-date: block-height,
            investigation-status: "pending",
            resolution: none,
            resolved-date: none
        })
        
        (var-set quality-report-counter report-id)
        
        ;; Update provider quality score based on severity
        (update-provider-quality-score provider severity)
        
        (ok report-id)
    )
)

(define-public (endorse-skill
    (skill-id uint)
    (endorsement-type (string-ascii 30))
    (endorsement-text (string-utf8 300))
    (credibility-weight uint)
)
    (let (
        (existing-endorsement (map-get? community-endorsements { skill-id: skill-id, endorser: tx-sender }))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (is-none existing-endorsement) ERR_ALREADY_VERIFIED)
        (asserts! (>= (len endorsement-text) u10) ERR_INVALID_INPUT)
        (asserts! (<= credibility-weight u10) ERR_INVALID_INPUT)
        
        (map-set community-endorsements { skill-id: skill-id, endorser: tx-sender } {
            endorsement-type: endorsement-type,
            endorsement-text: endorsement-text,
            credibility-weight: credibility-weight,
            timestamp: block-height,
            verified: false
        })
        
        (ok true)
    )
)

(define-public (conduct-skill-audit
    (skill-id uint)
    (provider principal)
    (audit-type (string-ascii 30))
    (audit-criteria (list 10 (string-ascii 100)))
    (findings (list 10 (string-utf8 200)))
    (compliance-score uint)
    (recommendations (string-utf8 500))
)
    (let (
        (audit-id (+ (var-get verification-counter) u1))
        (assessor (unwrap! (map-get? quality-assessors tx-sender) ERR_UNAUTHORIZED))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (get active assessor) ERR_UNAUTHORIZED)
        (asserts! (and (>= compliance-score u0) (<= compliance-score u100)) ERR_INVALID_INPUT)
        (asserts! (> (len audit-criteria) u0) ERR_INVALID_INPUT)
        
        (map-set skill-audits audit-id {
            audit-id: audit-id,
            skill-id: skill-id,
            provider: provider,
            audit-type: audit-type,
            auditor: tx-sender,
            audit-criteria: audit-criteria,
            findings: findings,
            compliance-score: compliance-score,
            recommendations: recommendations,
            audit-date: block-height,
            follow-up-required: (< compliance-score MIN_VERIFICATION_SCORE)
        })
        
        ;; Update assessor activity
        (map-set quality-assessors tx-sender (merge assessor {
            last-activity: block-height
        }))
        
        (ok audit-id)
    )
)

(define-public (create-improvement-plan
    (provider principal)
    (skill-id uint)
    (improvement-areas (list 5 (string-ascii 100)))
    (target-metrics (list 5 uint))
    (timeline uint)
    (resources-needed (string-utf8 300))
    (progress-milestones (list 5 (string-ascii 100)))
)
    (let (
        (plan-id (+ (var-get quality-report-counter) u1))
    )
        (asserts! (or (is-eq tx-sender provider)
                      (is-some (map-get? quality-assessors tx-sender))
                      (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
        (asserts! (> (len improvement-areas) u0) ERR_INVALID_INPUT)
        (asserts! (> timeline block-height) ERR_INVALID_INPUT)
        
        (map-set improvement-plans { provider: provider, skill-id: skill-id } {
            plan-id: plan-id,
            improvement-areas: improvement-areas,
            target-metrics: target-metrics,
            timeline: timeline,
            resources-needed: resources-needed,
            progress-milestones: progress-milestones,
            status: "active",
            created-date: block-height,
            target-completion: timeline
        })
        
        (ok plan-id)
    )
)

(define-public (resolve-quality-report
    (report-id uint)
    (resolution (string-utf8 500))
)
    (let (
        (report (unwrap! (map-get? quality-reports report-id) ERR_NOT_FOUND))
    )
        (asserts! (or (is-some (map-get? quality-assessors tx-sender))
                      (is-eq tx-sender CONTRACT_OWNER)) ERR_UNAUTHORIZED)
        (asserts! (is-eq (get investigation-status report) "pending") ERR_INVALID_INPUT)
        
        (map-set quality-reports report-id (merge report {
            investigation-status: "resolved",
            resolution: (some resolution),
            resolved-date: (some block-height)
        }))
        
        (ok true)
    )
)

(define-public (certify-assessor
    (assessor-address principal)
)
    (let (
        (assessor (unwrap! (map-get? quality-assessors assessor-address) ERR_NOT_FOUND))
    )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
        (asserts! (>= (get verification-count assessor) u10) ERR_INVALID_INPUT)
        (asserts! (>= (get accuracy-score assessor) u85) ERR_INVALID_INPUT)
        
        (map-set quality-assessors assessor-address (merge assessor {
            certified: true
        }))
        
        (ok true)
    )
)

;; read only functions
(define-read-only (get-quality-assessor (assessor-address principal))
    (map-get? quality-assessors assessor-address)
)

(define-read-only (get-skill-verification (verification-id uint))
    (map-get? skill-verifications verification-id)
)

(define-read-only (get-quality-report (report-id uint))
    (map-get? quality-reports report-id)
)

(define-read-only (get-provider-quality-score (provider principal))
    (map-get? provider-quality-scores provider)
)

(define-read-only (get-skill-endorsement (skill-id uint) (endorser principal))
    (map-get? community-endorsements { skill-id: skill-id, endorser: endorser })
)

(define-read-only (get-skill-audit (audit-id uint))
    (map-get? skill-audits audit-id)
)

(define-read-only (get-improvement-plan (provider principal) (skill-id uint))
    (map-get? improvement-plans { provider: provider, skill-id: skill-id })
)

(define-read-only (get-quality-standard (category (string-ascii 50)))
    (map-get? quality-standards category)
)

(define-read-only (get-total-verifications)
    (var-get verification-counter)
)

(define-read-only (get-total-quality-reports)
    (var-get quality-report-counter)
)

(define-read-only (get-system-status)
    (var-get system-active)
)

(define-read-only (calculate-overall-quality-score (provider principal))
    (let (
        (quality-data (map-get? provider-quality-scores provider))
    )
        (match quality-data
            data
                (let (
                    (skill-weight u30)
                    (delivery-weight u25)
                    (communication-weight u20)
                    (professional-weight u15)
                    (verification-weight u10)
                    (weighted-score 
                        (+ (* (get skill-accuracy data) skill-weight)
                           (* (get service-delivery data) delivery-weight)
                           (* (get communication data) communication-weight)
                           (* (get professionalism data) professional-weight)
                           (* (get verified-skills data) verification-weight))
                    )
                )
                    (/ weighted-score u100)
                )
            u0
        )
    )
)

;; private functions
(define-private (update-provider-quality-score (provider principal) (severity (string-ascii 20)))
    (let (
        (current-score (default-to 
            {overall-score: u100, skill-accuracy: u100, service-delivery: u100, communication: u100, professionalism: u100, total-reviews: u0, verified-skills: u0, quality-violations: u0, improvement-trend: "stable", last-updated: block-height}
            (map-get? provider-quality-scores provider)
        ))
        (penalty (if (is-eq severity "high") u20 
                    (if (is-eq severity "medium") u10 u5)))
    )
        (map-set provider-quality-scores provider (merge current-score {
            overall-score: (if (> (get overall-score current-score) penalty)
                              (- (get overall-score current-score) penalty)
                              u0),
            quality-violations: (+ (get quality-violations current-score) u1),
            improvement-trend: "declining",
            last-updated: block-height
        }))
    )
)

(define-private (calculate-assessor-accuracy (assessor principal))
    ;; Simplified accuracy calculation - in practice would analyze verification outcomes
    (let (
        (assessor-data (map-get? quality-assessors assessor))
    )
        (match assessor-data
            data
                (if (> (get verification-count data) u0)
                    (let ((calculated-score (+ u80 (/ (get verification-count data) u5))))
                        (if (> calculated-score u100) u100 calculated-score))
                    u100
                )
            u100
        )
    )
)

