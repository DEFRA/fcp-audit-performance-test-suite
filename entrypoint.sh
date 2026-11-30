#!/bin/sh
set -x

echo "run_id: $RUN_ID in $ENVIRONMENT"

NOW=$(date +"%Y%m%d-%H%M%S")

if [ -z "${JM_HOME}" ]; then
  JM_HOME=/opt/perftest
fi

JM_SCENARIOS=${JM_HOME}/scenarios
JM_REPORTS=${JM_HOME}/reports
JM_LOGS=${JM_HOME}/logs

mkdir -p ${JM_REPORTS} ${JM_LOGS}

SCENARIOFILE=${JM_SCENARIOS}/${TEST_SCENARIO}.jmx
REPORTFILE=${NOW}-perftest-${TEST_SCENARIO}-report.csv
LOGFILE=${JM_LOGS}/perftest-${TEST_SCENARIO}.log

DOMAIN=${DOMAIN:-fcp-audit.${ENVIRONMENT}.cdp-int.defra.cloud}
EVENT_DOMAIN=${EVENT_DOMAIN:-fcp-audit-publisher-stub.${ENVIRONMENT}.cdp-int.defra.cloud}
LOCAL_PORT=${LOCAL_PORT:-443}
LOCAL_EVENT_PORT=${LOCAL_EVENT_PORT:-443}
PROTOCOL=${PROTOCOL:-https}

PROXY_HOST=""
PROXY_PORT=""
if [ -n "${HTTP_PROXY}" ]; then
   # Extract host and port from HTTP_PROXY (format: http://host:port or https://host:port)
   PROXY_HOST=$(echo "${HTTP_PROXY}" | sed -E 's|^https?://([^:/]+).*|\1|')
   PROXY_PORT=$(echo "${HTTP_PROXY}" | sed -E 's|^https?://[^:]+:([0-9]+).*|\1|')

   if [ "${PROXY_PORT}" = "${HTTP_PROXY}" ]; then
      PROXY_PORT=""
   fi
   echo "Using proxy: ${PROXY_HOST}:${PROXY_PORT}"
fi

# Run the test suite
jmeter -n -t ${SCENARIOFILE} -e -l "${REPORTFILE}" -o ${JM_REPORTS} -j ${LOGFILE} -f \
-Jenv="${ENVIRONMENT}" \
-Jdomain="${DOMAIN}" \
-Jevent_domain="${EVENT_DOMAIN}" \
-Jport="${LOCAL_PORT}" \
-Jevent_port="${LOCAL_EVENT_PORT}" \
-Jprotocol="${PROTOCOL}" \
-Jdisable_events="${DISABLE_EVENTS:-false}" \
-Jingest_repetitions="${INGEST_REPETITIONS:-5000}" \
-Jingest_audit_events_per_repetition="${INGEST_AUDIT_EVENTS_PER_REPETITION:-2}" \
-Jingest_timeout_seconds="${INGEST_TIMEOUT_SECONDS:-600}" \
-Jingest_poll_interval_ms="${INGEST_POLL_INTERVAL_MS:-2000}" \
-Jingest_publishers="${INGEST_PUBLISHERS:-10}" \
-Japi_threads="${API_THREADS:-20}" \
-Japi_ramp_up_seconds="${API_RAMP_UP_SECONDS:-30}" \
-Japi_duration_seconds="${API_DURATION_SECONDS:-630}" \
-Japi_reads_per_second="${API_READS_PER_SECOND:-10}" \
-Jauth_enabled="${AUTH_ENABLED:-false}" \
-Jtenant_id="${TENANT_ID}" \
-Jclient_id="${CLIENT_ID}" \
-Jclient_secret="${CLIENT_SECRET}" \
-Jscope="${SCOPE}" \
-Jhttp_proxy="${HTTP_PROXY}"

test_exit_code=$?

# Publish the results into S3 so they can be displayed in the CDP Portal
if [ -n "$RESULTS_OUTPUT_S3_PATH" ]; then
  # Copy the CSV report file and the generated report files to the S3 bucket
   if [ -f "$JM_REPORTS/index.html" ]; then
      aws --endpoint-url=$S3_ENDPOINT s3 cp "$REPORTFILE" "$RESULTS_OUTPUT_S3_PATH/$REPORTFILE"
      aws --endpoint-url=$S3_ENDPOINT s3 cp "$JM_REPORTS" "$RESULTS_OUTPUT_S3_PATH" --recursive
      if [ $? -eq 0 ]; then
        echo "CSV report file and test results published to $RESULTS_OUTPUT_S3_PATH"
      fi
   else
      echo "$JM_REPORTS/index.html is not found"
      exit 1
   fi
else
   echo "RESULTS_OUTPUT_S3_PATH is not set"
   exit 1
fi

exit $test_exit_code
