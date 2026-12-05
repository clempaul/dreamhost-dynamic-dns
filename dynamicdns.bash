#!/bin/bash

# This script updates a DNS A record hosted by Dreamhost to your current IP
# address via the Dreamhost API.
#
# =============================================================================
#
# Copyright (c) 2013, Paul Clement
# All rights reserved.
#
# Additional changes and updates as noted via https://github.com/jgabello/dreamhost-dynamic-dns Copyright (c) 2014, Contributing Author
# See LICENSE for more details.

CONFIG_DIR="${XDG_CONFIG_HOME:=$HOME/.config}/dreamhost-dynamicdns" && mkdir -p "$CONFIG_DIR" && chmod 0700 "$CONFIG_DIR"
CONFIG_FILE="$CONFIG_DIR/config.sh"
#Default to IPV4
IP_TYPE="A"
IP4_ONLY="false"

if [ -f "$HOME/.config/dynamicdns" ]; then
  echo "Migrating to new config location."
  mv "$HOME/.config/dynamicdns" "$CONFIG_FILE"
fi

function usage {
  echo 'usage:  ' "$(basename "$0")" '[-Sdvlh46][-k API Key] [-D Domain] [-r Record] [-i New IP Address] [-L Logging (true/false)]'
}

function help {
  usage
  cat << EOF
  The options are as follows:

    -S Save any options provided via the command line to the configuration file.

    -d Save any options provided via the command line to the configuration file and do not update DNS.

    -h this help text

    -4 IPv4 only (Otherwise will try IPv4 first and then fall back to IPv6)

    -6 IPv6 only. (Only use IPv6)

    -v Enable verbose mode.

    -l Enable list-only mode, showing only current value returned by the Dreamhost API.

    -k API Key
    DreamHost API key with dns:read and dns:write permissions.

    -D Domain
    DNS zone (for example example.com). Set explicitly for multi-label domains.

    -r Record
    The DNS Record to be updated.

    -i IP Address
    Specify the IPv4 Address to update the Record to.
    If no address is specified, the utility will use dig to
    obtain the current public IPv4 Address of your computer.

    -L (true/false)
    Enables system logging via the logger command. The configuration file sets logging to true by default.

EOF
}

# Function to validate IPv4
function is_ipv4 {
    [[ $1 =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}$ ]]
}

# Function to validate IPv6
function is_ipv6 {
    [[ $1 =~ ^([0-9a-fA-F]{0,4}:){1,7}[0-9a-fA-F]{0,4}$ ]]
}

# Function to get IP from a given service and regex pattern
function get_ip {
  local this_IPV=$1
  local this_IP_TYPE
  if [[ "$this_IPV" == 4 ]]; then
    this_IP_TYPE="A"
  else
    this_IP_TYPE="AAAA"
  fi
  if [ "$VERBOSE" = "true" ]; then
    echo "No IP Address provided, obtaining public IP" >&2
  fi
  # Try multiple resolvers (in case they don't respond)
  RESOLVERS="
    o-o.myaddr.l.google.com:ns1.google.com:TXT
    myip.opendns.com:resolver1.opendns.com:$this_IP_TYPE
    whoami.akamai.net:ns1-1.akamaitech.net:$this_IP_TYPE
    o-o.myaddr.l.google.com:ns2.google.com:TXT
    myip.opendns.com:resolver2.opendns.com:$this_IP_TYPE
    o-o.myaddr.l.google.com:ns3.google.com:TXT
    myip.opendns.com:resolver3.opendns.com:$this_IP_TYPE
    o-o.myaddr.l.google.com:ns4.google.com:TXT
    myip.opendns.com:resolver4.opendns.com:$this_IP_TYPE
  "

  for ENTRY in $RESOLVERS; do
    IFS=':' read -r OWN_HOSTNAME RESOLVER DNS_RECORD <<< "$ENTRY"
    if [ "$VERBOSE" = "true" ]; then
      echo "Running: dig -$this_IPV +short" "$DNS_RECORD" "$OWN_HOSTNAME" @"$RESOLVER" >&2
    fi
    if IP=$(dig -"$this_IPV" +short "$DNS_RECORD" "$OWN_HOSTNAME" @"$RESOLVER"); then
      break
    fi
    logStatus "notice" "Failed to obtain current IP$this_IPV address using $RESOLVER"
  done

  IP=${IP//\"/}

  echo "$IP"
}


function createConfigurationFile {
  umask 077
  cat << EOF > "$CONFIG_FILE"
# Dreamhost Dynamic DNS Updater Configuration file.  This file
# allows you to set the basic parameters to update Dreamhost
# dynamic dns without command line options.
# There are three basic parameters:
#
# KEY
# This parameter is your Dreamhost API Key.  The parameter should
# be specified as a STRING.  Your API KEY must be given the the
# following permissions in the Dreamhost webpanel:
# - dns:read
# - dns:write

KEY=

# RECORD
# This parameter specifies which DNS A record you wish to update
# with this script.

RECORD=

# DOMAIN
DOMAIN=

# LOGGING
# Logging enables script output to the system log in OSX or Linux
# This parameter accepts a BOOLEAN.  By default this parameter is
# set to "true".
#

LOGGING=true
EOF

  return 0
}

function logStatus {
  local LEVEL=$1
  local MESSAGE=$2
  if [ "$LOGGING" = "true" ]; then
    if [ "$LEVEL" = "error" ]; then
      logger -p syslog.err -t "$(basename "$0")" "$MESSAGE"
    elif [ "$LEVEL" = "notice" ]; then
      logger -p syslog.notice -t "$(basename "$0")" "$MESSAGE"
    elif [ "$LEVEL" = "alert" ]; then
      logger -p syslog.alert -t "$(basename "$0")" "$MESSAGE"
    fi
  fi
  if [ "$VERBOSE" = "true" ]; then
    echo "$(basename "$0")" "$MESSAGE"
  fi
  return 0
}

function saveConfiguration {
  if [ -n "$1" ]; then
    sed -i -e "s/^KEY=.*$/KEY=$1/" "$CONFIG_FILE"
    if [ "$VERBOSE" = "true" ]; then
      echo "Saving KEY to configuration file"
    fi
  fi

  if [ -n "$2" ]; then
    sed -i -e "s/^RECORD=.*$/RECORD=$2/" "$CONFIG_FILE"
    if [ "$VERBOSE" = "true" ]; then
      echo "Saving RECORD to configuration file"
    fi

  fi
  if [ -n "$3" ]; then
    sed -i -e "s/^LOGGING=.*$/LOGGING=$3/" "$CONFIG_FILE"
    if [ "$VERBOSE" = "true" ]; then
      echo "Saving LOGGING to configuration file"
    fi
  fi
  if [ -n "$4" ]; then
    sed -i -e "s/^DOMAIN=.*$/DOMAIN=$4/" "$CONFIG_FILE"
    if [ "$VERBOSE" = "true" ]; then
      echo "Saving DOMAIN to configuration file"
    fi
  fi
  return 0
}

VERBOSE="false"
LISTONLY="false"
#Get Command Line Options
while getopts "L:i:k:r:D:Sdvhl46" OPTS
do
  case $OPTS in
    L)
    if [ "$OPTARG" != "true" ] && [ "$OPTARG" != "false" ]; then
      echo "$(basename "$0")" " Invalid Parameters -- L"
      logStatus "error" "Invalid Parameters -- L"
      usage
      exit 1
    fi

    OPTLOGGING=$OPTARG
    ;;

    4)
    IP_TYPE="A"
    IP4_ONLY="true"
    ;;

    6)
    IP_TYPE="AAAA"
    ;;

    h)
    help
    exit 0
    ;;

    v)
    VERBOSE="true"
    ;;

    k)
    OPTKEY=$OPTARG
    ;;

    l)
    LISTONLY="true"
    ;;

    r)
    OPTRECORD=$OPTARG
    ;;

    D)
    OPTDOMAIN=$OPTARG
    ;;

    i)
    if [[ $OPTARG =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]];
    then
      OPTIP=$OPTARG
    else
      echo "$(basename "$0")" " Invalid Parameters -- i"
      logStatus "error" "Invalid Parameters -- i"
      usage
      exit 1
    fi
    ;;

    S)
    SAVE="true"
    ;;

    d)
    SAVEONLY="true"
    ;;

    ?)
    usage
    exit 1
    ;;
  esac
done

#Check for Configuration File

if [ ! -f "$CONFIG_FILE" ]; then
  logStatus "notice" "Configuration File Not Found. Creating new configuration file."
  createConfigurationFile
fi

# Load Configuration File
# shellcheck disable=SC1090
source "$CONFIG_FILE"

OS_PREREQS=(curl jq sed dig)

NOT_FOUND=()
for cmd in "${OS_PREREQS[@]}"; do
  if [ ! "$(which "$cmd")" ]; then
    NOT_FOUND+=("$cmd")
  fi
done

if [ ${#NOT_FOUND[@]} -gt 0 ]; then
  echo "$(basename "$0")" "ERROR: Missing Depenencies: ${NOT_FOUND[*]}"
  logStatus "error" "Missing Dependencies: ${NOT_FOUND[*]}"
  exit 1
fi

if [ -z "$OPTKEY" ]; then
  if [ -z "$KEY" ]; then
    echo "$(basename "$0")" ": missing parameter -- KEY"
    logStatus "error" "Missing Parameter -- KEY"
    usage
    exit 1
  fi
else KEY="$OPTKEY"
fi

if [ -z "$OPTRECORD" ]; then
  if [ -z "$RECORD" ]; then
    echo "$(basename "$0")" ": missing parameter -- RECORD"
    logStatus "error" "Missing Parameter -- RECORD"
    usage
   exit 1
  fi
else RECORD="$OPTRECORD"
fi

if [ -n "$OPTDOMAIN" ]; then
  DOMAIN="$OPTDOMAIN"
fi
if [ -z "$DOMAIN" ]; then
  if [[ "$RECORD" == *.*.* ]]; then
    DOMAIN=${RECORD#*.}
  elif [[ "$RECORD" == *.* ]]; then
    DOMAIN="$RECORD"
  else
    echo "$(basename "$0")" ": set DOMAIN with -D or in config"
    logStatus "error" "Missing Parameter -- DOMAIN"
    exit 1
  fi
  logStatus "notice" "Inferred zone '$DOMAIN'; set DOMAIN explicitly for multi-label domains"
fi

if [ $VERBOSE = "true" ]; then
  echo "Using API Key: $KEY"
  echo "Updating RECORD: $RECORD"
fi

if [ "$SAVE" == "true" ] || [ "$SAVEONLY" == "true" ]; then
  saveConfiguration "$OPTKEY" "$OPTRECORD" "$OPTLOGGING" "$OPTDOMAIN"
fi

if [ "$SAVEONLY" == "true" ]; then
  if [ $VERBOSE = "true" ]; then
    echo "Saving Configuration File and Exiting"
  fi
  exit 0
fi

if [ -z "$OPTIP" ]; then
  #Test for IP4 first unless the -6 flag is set (IPV6 only)
  if [[ $IP_TYPE == "A" ]]; then
    IP=$(get_ip 4)
    if ! is_ipv4 "$IP"; then
      #fallback to IP6? 
      if [[ "$IP4_ONLY" == "true" ]]; then
        logStatus "error" "Failed to obtain current IPv4 address. No fallback to IPv6"
        exit 3
      else
        echo "Attempting IPv6 as IPv4 failed" >&2
        IP_TYPE="AAAA"
        IP=$(get_ip 6)
        if ! is_ipv6 "$IP"; then
          logStatus "error" "Failed to obtain current IPv4 OR IPv6 address"
          exit 3
        fi
      fi
    fi
  else
    IP=$(get_ip 6)
    if ! is_ipv6 "$IP"; then
      logStatus "error" "Failed to obtain current IPv6 address"
      exit 3
    fi
  fi
  if [ $VERBOSE = "true" ]; then
    echo "Found current public IP: $IP" >&2
  fi
else
  IP="$OPTIP"
fi

# The new API identifies an update using the exact record value returned by GET.
if [[ "$RECORD" == "$DOMAIN" ]]; then
  RECORD_NAME="@"
elif [[ "$RECORD" == *".$DOMAIN" ]]; then
  RECORD_NAME="${RECORD%."$DOMAIN"}"
else
  RECORD_NAME="$RECORD"
fi

API_URL="https://api.dreamhost.com/v1/dns/$DOMAIN"

function waitForTask {
  local task_id=$1
  local task_status
  local attempts=0
  local max_attempts=120

  if [ -z "$task_id" ]; then
    logStatus "error" "DreamHost accepted the request but did not return a task ID"
    return 1
  fi

  while [ "$attempts" -lt "$max_attempts" ]; do
    if ! task_response=$(curl --fail --silent --show-error \
      -H "Authorization: Bearer $KEY" -H "Accept: application/json" \
      "https://api.dreamhost.com/v1/tasks/$task_id"); then
      logStatus "error" "Failed to retrieve DreamHost task $task_id status"
      return 1
    fi

    task_status=$(printf '%s' "$task_response" | jq -r '.status // empty')
    case "$task_status" in
      success)
        logStatus "notice" "DreamHost task $task_id completed successfully"
        return 0
        ;;
      scheduled)
        sleep 5
        attempts=$((attempts + 1))
        ;;
      failure|died|killed|canceled)
        logStatus "error" "DreamHost task $task_id ended with status '$task_status'"
        return 1
        ;;
      *)
        logStatus "error" "Unexpected status in DreamHost task $task_id response"
        return 1
        ;;
    esac
  done

  logStatus "error" "Timed out waiting for DreamHost task $task_id after 10 minutes"
  return 1
}

if ! LIST_RESP=$(curl --fail --silent --show-error --get \
  -H "Authorization: Bearer $KEY" -H "Accept: application/json" \
  --data-urlencode "name=$RECORD_NAME" --data-urlencode "type=$IP_TYPE" "$API_URL"); then
  logStatus "error" "Failed to retrieve DNS records from DreamHost API"
  exit 1
fi

if ! printf '%s' "$LIST_RESP" | jq -e '.data | type == "array"' >/dev/null; then
  logStatus "error" "Invalid DNS response from DreamHost API"
  exit 1
fi
CURRENT_RECORD=$(printf '%s' "$LIST_RESP" | jq -c --arg name "$RECORD_NAME" --arg type "$IP_TYPE" \
  '[.data[] | select(.name == $name and .type == $type)] | first // empty')
if [ -z "$CURRENT_RECORD" ]; then
  if [ "$LISTONLY" = "true" ]; then
    logStatus "error" "Record '$RECORD_NAME' ($IP_TYPE) not found in zone '$DOMAIN'"
    exit 1
  fi

  REQUEST_BODY=$(jq -cn --arg name "$RECORD_NAME" --arg type "$IP_TYPE" --arg ip "$IP" \
    '{records:[{name:$name,type:$type,fields:{ip:$ip}}]}')
  if ! RESPONSE=$(curl --fail --silent --show-error -X POST \
    -H "Authorization: Bearer $KEY" -H "Accept: application/json" \
    -H "Content-Type: application/json" --data "$REQUEST_BODY" "$API_URL"); then
    logStatus "error" "Failed to create DNS record through DreamHost API"
    exit 1
  fi
  TASK_ID=$(printf '%s' "$RESPONSE" | jq -r '.taskId // empty')
  logStatus "notice" "DNS record creation submitted to DreamHost (task ${TASK_ID:-unknown})"
  waitForTask "$TASK_ID"
  exit $?
fi
if [ "$(printf '%s' "$CURRENT_RECORD" | jq -r '.isProtected // false')" = "true" ]; then
  logStatus "error" "Record '$RECORD_NAME' is protected and cannot be updated"
  exit 1
fi

OLD_VALUE=$(printf '%s' "$CURRENT_RECORD" | jq -r '.value // empty')
if [ "$LISTONLY" = "true" ]; then
  printf '%s %s %s\n' "$RECORD_NAME" "$IP_TYPE" "$OLD_VALUE"
  exit 0
fi
if [ "$OLD_VALUE" = "$IP" ]; then
  logStatus "notice" "Record up to date"
  exit 0
fi

REQUEST_BODY=$(jq -cn --arg name "$RECORD_NAME" --arg type "$IP_TYPE" --arg value "$OLD_VALUE" --arg ip "$IP" \
  '{currentRecord:{name:$name,type:$type,value:$value},newRecord:{name:$name,type:$type,fields:{ip:$ip}}}')
if ! RESPONSE=$(curl --fail --silent --show-error -X PUT \
  -H "Authorization: Bearer $KEY" -H "Accept: application/json" \
  -H "Content-Type: application/json" --data "$REQUEST_BODY" "$API_URL"); then
  logStatus "error" "Failed to update DNS record through DreamHost API"
  exit 1
fi
TASK_ID=$(printf '%s' "$RESPONSE" | jq -r '.taskId // empty')
logStatus "notice" "DNS record update submitted to DreamHost (task ${TASK_ID:-unknown})"
waitForTask "$TASK_ID"
exit $?
