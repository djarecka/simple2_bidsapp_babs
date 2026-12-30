#!/bin/bash
# FSL-NIDM BABS Script
# Usage: ./fsl-nidm_babs_script.sh <site_name> <dataset_name> [processing_level]
#
# Arguments:
#   site_name         - Site identifier (e.g., Caltech, Brown)
#   dataset_name      - Dataset identifier (e.g., study-ABIDE, study-ADHD200)
#   processing_level  - Optional: "subject" or "session" (default: subject)
#
# Examples:
#   Single-session dataset:  ./fsl-nidm_babs_script.sh Caltech study-ABIDE
#   Multi-session dataset:   ./fsl-nidm_babs_script.sh Brown study-ADHD200 session
#
# Optional environment variable:
#   RUN_DATE=YYMMDD   - Use specific date instead of auto-generated
#   FSL_VERSION=X.Y.Z - Run fsl-nidm_bidsapp-X.Y.Z.sif (default 0.1.0); also
#                       sets the container name and zip version
#   BABS_NIDM_DERIV   - This image pins pynidm 4.5.7 (not 5.0.0 like the other
#                       three apps' current images), so it needs
#                       BABS_NIDM_DERIV=nidm_4.5.0 explicitly -- babs_common.sh's
#                       default (nidm_5.0.0) will be refused by
#                       babs_require_nidm_match below until an FSL image built
#                       against PyNIDM 5 exists.

# Get the directory where this script is located
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Source the common functions library
source "${SCRIPT_DIR}/babs_common.sh"

# ============================================================================
# FSL-NIDM-specific configuration
# ============================================================================
APP_NAME="fsl-nidm"
SCRATCH_DIR="$SCRATCH_DIR_FSL"
CONTAINER_DS_NAME="fsl-nidm_bidsapp-container"
# Every fsl-nidm_bidsapp image so far (through at least 0.1.0) pins
# pynidm<5.0.0 (currently 4.5.7) -- fsl_seg_to_nidm's subject-lookup code
# predates the PyNIDM 5 rewrite. No version is on PyNIDM 5 yet, so the
# "first version on PyNIDM 5" boundary babs_require_nidm_match wants is
# passed as a version number nothing has reached (99.0.0): every real
# FSL_VERSION compares as earlier than that, so the check always resolves to
# PyNIDM 4 until a real PyNIDM-5 FSL image exists -- replace 99.0.0 with that
# version's number at that point, the way the other three apps' wrappers do.
FSL_VERSION="${FSL_VERSION:-0.1.0}"
babs_resolve_version FSL_VERSION "$FSL_VERSION"
babs_require_nidm_match FSL_VERSION "$FSL_VERSION" 99.0.0
CONTAINER_NAME="fsl-nidm-bidsapp-${ZIP_VERSION}"
SIF_FILENAME="fsl-nidm_bidsapp-${FSL_VERSION}.sif"
SIF_ALT_PATHS=()   # searched after BASE_DIR; add more via SIF_SEARCH_DIRS in .env

# ============================================================================
# Parse arguments
# ============================================================================
babs_parse_args "$@"

# Initialize run date (auto-generate or use env var)
babs_init_run_date

# ============================================================================
# Set up logging
# ============================================================================
babs_setup_logging "$SCRATCH_DIR" "$APP_NAME"
echo "Environment: SCRATCH_DIR=$SCRATCH_DIR, BASE_DIR=$BASE_DIR"
echo "Processing site: $SITE_NAME for dataset: $DATASET_NAME"
echo "Processing level: $PROCESSING_LEVEL"

# ============================================================================
# Set up environment
# ============================================================================
babs_setup_env

# ============================================================================
# Create directories
# ============================================================================
RUN_DIR="${SCRATCH_DIR}/${DATASET_NAME}_site-${SITE_NAME}_${RUN_DATE}"
COMPUTE_DIR="${SCRATCH_DIR_COMPUTE}/fsl-nidm_compute_${RUN_DATE}"

# Stop before any image is copied if this site already has a project.
OUTPUT_DIR="$(babs_study_output_dir "$DATASET_NAME" "$SITE_NAME" "fsl-nidm" "$FSL_VERSION")" || exit 1
babs_check_no_project "$OUTPUT_DIR"
babs_check_older_projects "$DATASET_NAME" "$SITE_NAME" "fsl-nidm" "$CONTAINER_NAME" "$OUTPUT_DIR"

mkdir -p "$RUN_DIR" "$COMPUTE_DIR" || exit 1
cd "$RUN_DIR" || exit 1
echo "Current directory: $PWD"

# ============================================================================
# Set up container
# ============================================================================
babs_setup_container \
    "$APP_NAME" \
    "$CONTAINER_DS_NAME" \
    "$CONTAINER_NAME" \
    "$SIF_FILENAME" \
    "${SIF_ALT_PATHS[@]}"

# ============================================================================
# Prepare YAML config
# ============================================================================
# Define paths for YAML substitution
BIDS_ORIGIN="${DATALAD_SET_DIR}/${DATASET_NAME}/site-${SITE_NAME}/sourcedata/raw"
NIDM_ORIGIN="$(babs_nidm_origin "$DATASET_NAME" "$SITE_NAME")"

CONFIG_PATH="${RUN_DIR}/config_fsl-nidm.yaml"

babs_prepare_yaml_config \
    "${SCRIPT_DIR}/config_fsl-nidm.yaml" \
    "$CONFIG_PATH" \
    "BIDS_ORIGIN=${BIDS_ORIGIN}" \
    "NIDM_ORIGIN=${NIDM_ORIGIN}" \
    "COMPUTE_SPACE=${COMPUTE_DIR}" \
    "RUN_DATE=${RUN_DATE}" \
    "PROCESSING_LEVEL=${PROCESSING_LEVEL}" \
    "ZIP_VERSION=${ZIP_VERSION}"

babs_check_zip_version "$CONFIG_PATH" FSL_VERSION

babs_configure_session_selection "$CONFIG_PATH" "$PROCESSING_LEVEL" || exit 1

echo "BIDS origin URL: $BIDS_ORIGIN"
echo "NIDM origin URL: $NIDM_ORIGIN"

# ============================================================================
# Check NIDM directory
# ============================================================================
babs_check_nidm "$DATASET_NAME" "$SITE_NAME"

# ============================================================================
# Initialize BABS and submit
# ============================================================================
babs_init_and_submit \
    "${PWD}/${CONTAINER_DS_NAME}" \
    "$CONTAINER_NAME" \
    "$CONFIG_PATH" \
    "$OUTPUT_DIR" \
    "$PROCESSING_LEVEL"

# ============================================================================
# Print completion message
# ============================================================================
babs_print_completion "$OUTPUT_DIR"
