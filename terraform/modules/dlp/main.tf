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
  description  = "Per-category US PII de-identification: sensitive IDs are masked, contact/network info replaced with type tokens"

  deidentify_config {
    info_type_transformations {

      # ── Category 1: Government-issued identity documents ─────────────────────
      # Full character masking — these numbers must never appear in output.
      # SSN "123-45-6789" → "***-**-****"
      transformations {
        info_types { name = "US_SOCIAL_SECURITY_NUMBER" }
        info_types { name = "US_INDIVIDUAL_TAXPAYER_IDENTIFICATION_NUMBER" }
        info_types { name = "US_PASSPORT" }
        info_types { name = "US_DRIVERS_LICENSE_NUMBER" }

        primitive_transformation {
          character_mask_config {
            masking_character = "*"
            number_to_mask    = 0     # 0 = mask every character
            reverse_order     = false
          }
        }
      }

      # ── Category 2: Financial account numbers ────────────────────────────────
      # Full character masking — account numbers are high-risk if leaked.
      # "4111 1111 1111 1111" → "**** **** **** ****"
      transformations {
        info_types { name = "CREDIT_CARD_NUMBER" }
        info_types { name = "US_BANK_ROUTING_MICR" }
        info_types { name = "IBAN_CODE" }

        primitive_transformation {
          character_mask_config {
            masking_character = "*"
            number_to_mask    = 0
            reverse_order     = false
          }
        }
      }

      # ── Category 3: Health record identifiers ────────────────────────────────
      # Full character masking — HIPAA-adjacent data.
      transformations {
        info_types { name = "MEDICAL_RECORD_NUMBER" }

        primitive_transformation {
          character_mask_config {
            masking_character = "*"
            number_to_mask    = 0
            reverse_order     = false
          }
        }
      }

      # ── Category 4: Contact & identity tokens ────────────────────────────────
      # Replace with the info-type name in brackets — preserves sentence structure
      # while removing the actual value.
      # "Call John at 555-867-5309" → "Call [PERSON_NAME] at [PHONE_NUMBER]"
      # "Email jane@example.com"    → "Email [EMAIL_ADDRESS]"
      transformations {
        info_types { name = "PERSON_NAME" }
        info_types { name = "EMAIL_ADDRESS" }
        info_types { name = "PHONE_NUMBER" }
        info_types { name = "STREET_ADDRESS" }
        info_types { name = "DATE_OF_BIRTH" }

        primitive_transformation {
          # replace_with_info_type_config is a boolean flag (not a block).
          # Setting true instructs DLP to substitute each finding with its
          # bracketed type name, e.g. [EMAIL_ADDRESS].
          replace_with_info_type_config = true
        }
      }

      # ── Category 5: Network identifiers ──────────────────────────────────────
      # Replace with token — IP addresses are less sensitive than SSNs but
      # can still be used for re-identification.
      transformations {
        info_types { name = "IP_ADDRESS" }

        primitive_transformation {
          replace_with_info_type_config = true
        }
      }

    }
  }
}
