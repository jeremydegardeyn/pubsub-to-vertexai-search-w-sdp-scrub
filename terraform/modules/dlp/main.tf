# Cloud Sensitive Data Protection (DLP) templates
# These define WHAT to detect (inspect) and HOW to transform it (deidentify).
# Detected PII spans are replaced with their info-type name, e.g.:
#   "Call John at 555-0100"  →  "Call [PERSON_NAME] at [PHONE_NUMBER]"

resource "google_data_loss_prevention_inspect_template" "us_pii" {
  parent       = "projects/${var.project_id}/locations/${var.region}"
  display_name = "US PII Inspect Template"
  description  = "Detects common US personally identifiable information"

  inspect_config {
    # ── Core identity ──────────────────────────────────────────────────────────
    info_types { name = "PERSON_NAME" }
    info_types { name = "DATE_OF_BIRTH" }
    info_types { name = "US_SOCIAL_SECURITY_NUMBER" }
    info_types { name = "US_INDIVIDUAL_TAXPAYER_IDENTIFICATION_NUMBER" }
    info_types { name = "US_PASSPORT" }
    info_types { name = "US_DRIVERS_LICENSE_NUMBER" }

    # ── Contact info ───────────────────────────────────────────────────────────
    info_types { name = "EMAIL_ADDRESS" }
    info_types { name = "PHONE_NUMBER" }
    info_types { name = "STREET_ADDRESS" }

    # ── Financial ─────────────────────────────────────────────────────────────
    info_types { name = "CREDIT_CARD_NUMBER" }
    info_types { name = "US_BANK_ROUTING_MICR" }
    info_types { name = "IBAN_CODE" }

    # ── Health ────────────────────────────────────────────────────────────────
    info_types { name = "MEDICAL_RECORD_NUMBER" }

    # ── Network ───────────────────────────────────────────────────────────────
    info_types { name = "IP_ADDRESS" }

    # Only flag findings with at least LIKELY confidence to reduce false positives
    min_likelihood = "LIKELY"

    limits {
      max_findings_per_item    = 0   # 0 = unlimited
      max_findings_per_request = 0
    }
  }
}

resource "google_data_loss_prevention_deidentify_template" "us_pii" {
  parent       = "projects/${var.project_id}/locations/${var.region}"
  display_name = "US PII Deidentify Template"
  description  = "Replaces detected PII spans with their info-type name token"

  deidentify_config {
    info_type_transformations {
      # Apply the same transformation to ALL detected info types
      transformations {
        primitive_transformation {
          # Replaces each PII span with its type name, e.g. [PERSON_NAME]
          # This preserves sentence structure while removing actual PII values
          replace_with_info_type_config {}
        }
      }
    }
  }
}
