#!/usr/bin/env bash

set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TAG="[[Spring Framework]]"
APPLY=false

if [[ "${1:-}" == "--apply" ]]; then
  APPLY=true
elif [[ -n "${1:-}" ]]; then
  echo "Usage: $0 [--apply]"
  exit 1
fi

CREATED=0
SKIPPED=0
MISSING=0

# Find a package directory by its name, regardless of Pack number.
find_package() {
  local package="$1"
  local matches=()

  while IFS= read -r -d '' dir; do
    matches+=("$dir")
  done < <(
    find "$ROOT" -mindepth 1 -maxdepth 1 \
      -type d -name "Pack * ($package)" -print0
  )

  if ((${#matches[@]} == 1)); then
    printf '%s\n' "${matches[0]}"
  elif ((${#matches[@]} > 1)); then
    echo "[ERROR] Multiple directories found for: $package" >&2
    return 2
  else
    return 1
  fi
}

# Determine the next note number in a package.
next_note_number() {
  local dir="$1"
  local max=-1
  local file
  local name

  while IFS= read -r -d '' file; do
    name="${file##*/}"

    if [[ "$name" =~ ^([0-9]+)[[:space:]]*- ]]; then
      local number=$((10#${BASH_REMATCH[1]}))
      ((number > max)) && max=$number
    fi
  done < <(find "$dir" -maxdepth 1 -type f -name '*.md' -print0)

  echo $((max + 1))
}

# Check whether a note with this title already exists.
note_exists() {
  local dir="$1"
  local title="$2"
  local file

  while IFS= read -r -d '' file; do
    if [[ "${file##*/}" == *" - $title.md" ]]; then
      return 0
    fi
  done < <(find "$dir" -maxdepth 1 -type f -name '*.md' -print0)

  return 1
}

# Create notes for one Spring project.
add_notes() {
  local package="$1"
  shift

  local dir
  if ! dir="$(find_package "$package")"; then
    echo "[MISSING] Package not found: $package"
    ((MISSING += 1))
    return
  fi

  local next
  next="$(next_note_number "$dir")"

  echo
  echo "[$package]"

  local title
  for title in "$@"; do

    if note_exists "$dir" "$title"; then
      echo "  [SKIP] $title"
      ((SKIPPED += 1))
      continue
    fi

    printf -v prefix "%02d" "$next"
    local filename="$prefix - $title.md"
    local filepath="$dir/$filename"

    if [[ "$APPLY" == true ]]; then
      # noclobber prevents accidental overwriting.
      if (
        set -o noclobber
        printf '%s\n' "$TAG" >"$filepath"
      ); then
        echo "  [CREATED] $filename"
        ((CREATED += 1))
      else
        echo "  [ERROR] Could not create $filename" >&2
        exit 1
      fi
    else
      echo "  [WOULD CREATE] $filename"
      ((CREATED += 1))
    fi

    ((next += 1))
  done
}

# --------------------------------------------------
# 24 - Spring AI
# --------------------------------------------------

add_notes "Spring AI" \
  "Spring AI Overview" \
  "Spring AI Architecture" \
  "Chat Models" \
  "ChatClient API" \
  "Prompts and Prompt Templates" \
  "Structured Output" \
  "Embedding Models" \
  "Vector Databases and Vector Stores" \
  "Retrieval Augmented Generation (RAG)" \
  "AI Tools and Function Calling" \
  "Advisors API" \
  "AI Model Evaluation and Testing" \
  "AI Observability"

# --------------------------------------------------
# 25 - Spring Session
# --------------------------------------------------

add_notes "Spring Session" \
  "Spring Session Overview" \
  "HTTP Session Architecture" \
  "Session Repository" \
  "Spring Session with JDBC" \
  "Spring Session with Redis" \
  "Session Configuration" \
  "Session Serialization" \
  "Session Expiration and Cleanup" \
  "Session Concurrency and Security" \
  "Spring Security Integration"

# --------------------------------------------------
# 26 - Spring for GraphQL
# --------------------------------------------------

add_notes "Spring for GraphQL" \
  "Spring for GraphQL Overview" \
  "GraphQL Fundamentals" \
  "GraphQL Schema Definition Language" \
  "Queries and Mutations" \
  "GraphQL Controllers" \
  "Data Fetchers and Argument Binding" \
  "GraphQL Scalars and Types" \
  "Pagination and Sorting" \
  "GraphQL Error Handling" \
  "GraphQL Security" \
  "GraphQL Subscriptions" \
  "Testing GraphQL APIs"

# --------------------------------------------------
# 27 - Spring Integration
# --------------------------------------------------

add_notes "Spring Integration" \
  "Spring Integration Overview" \
  "Enterprise Integration Patterns" \
  "Message and Message Headers" \
  "Message Channels" \
  "Message Endpoints" \
  "Message Transformers" \
  "Message Filters" \
  "Message Routers" \
  "Service Activators and Gateways" \
  "Channel Adapters" \
  "Integration Flows and Java DSL" \
  "Error Handling in Spring Integration" \
  "Testing Integration Flows"

# --------------------------------------------------
# 28 - Spring HATEOAS
# --------------------------------------------------

add_notes "Spring HATEOAS" \
  "Spring HATEOAS Overview" \
  "Hypermedia and HATEOAS Fundamentals" \
  "Representation Models" \
  "Links and Link Relations" \
  "Affordances" \
  "Representation Model Assemblers" \
  "HAL Media Type" \
  "Pagination with Hypermedia" \
  "HATEOAS in REST APIs" \
  "Testing Hypermedia Responses"

# --------------------------------------------------
# 29 - Spring Modulith
# --------------------------------------------------

add_notes "Spring Modulith" \
  "Spring Modulith Overview" \
  "Modular Monolith Architecture" \
  "Application Modules" \
  "Module Boundaries and Encapsulation" \
  "Module Verification" \
  "Application Module Events" \
  "Event Publication Registry" \
  "Integration Testing Modules" \
  "Module Documentation" \
  "Observability and Runtime Support"

# --------------------------------------------------
# 30 - Spring REST Docs
# --------------------------------------------------

add_notes "Spring REST Docs" \
  "Spring REST Docs Overview" \
  "Test-Driven API Documentation" \
  "REST Docs Setup" \
  "Request and Response Snippets" \
  "Request and Response Fields" \
  "Path Parameters and Query Parameters" \
  "Links and Hypermedia Documentation" \
  "Custom Snippets" \
  "Asciidoctor Integration" \
  "REST Docs with MockMvc" \
  "REST Docs with WebTestClient" \
  "Documentation in CI Pipelines"

# --------------------------------------------------
# 31 - Spring Batch
# --------------------------------------------------

add_notes "Spring Batch" \
  "Spring Batch Overview" \
  "Batch Processing Architecture" \
  "Jobs and Job Instances" \
  "Job Parameters and Job Execution" \
  "Steps and Step Execution" \
  "Chunk-Oriented Processing" \
  "ItemReader" \
  "ItemProcessor" \
  "ItemWriter" \
  "Tasklet-Based Processing" \
  "JobRepository and JobLauncher" \
  "Restartability and Job Recovery" \
  "Retry and Skip Logic" \
  "Partitioning and Parallel Processing" \
  "Testing Spring Batch Jobs"

# --------------------------------------------------
# 32 - Spring AMQP
# --------------------------------------------------

add_notes "Spring AMQP" \
  "Spring AMQP Overview" \
  "AMQP Fundamentals" \
  "RabbitMQ Architecture" \
  "Exchanges Queues and Bindings" \
  "RabbitTemplate" \
  "Message Listeners" \
  "Message Conversion" \
  "Acknowledgements and Delivery Modes" \
  "Retries and Dead Letter Exchanges" \
  "RabbitMQ Transactions" \
  "Testing Spring AMQP Applications"

# --------------------------------------------------
# 33 - Spring for Apache Kafka
# --------------------------------------------------

add_notes "Spring for Apache Kafka" \
  "Spring Kafka Overview" \
  "Apache Kafka Fundamentals" \
  "Topics Partitions and Offsets" \
  "Kafka Producers" \
  "Kafka Consumers" \
  "Consumer Groups and Rebalancing" \
  "KafkaTemplate" \
  "Kafka Listener Containers" \
  "Message Serialization and Deserialization" \
  "Kafka Transactions" \
  "Error Handling and Retry Topics" \
  "Dead Letter Topics" \
  "Kafka Streams Integration" \
  "Testing Spring Kafka Applications"

# --------------------------------------------------
# 34 - Spring LDAP
# --------------------------------------------------

add_notes "Spring LDAP" \
  "Spring LDAP Overview" \
  "LDAP Fundamentals" \
  "Directory Information Tree" \
  "Distinguished Names and Entries" \
  "LDAP Filters and Search" \
  "LdapTemplate" \
  "LDAP Authentication" \
  "LDAP Authorities and User Mapping" \
  "LDAP Connection Security and TLS" \
  "Testing Spring LDAP Applications"

# --------------------------------------------------
# 35 - Spring Shell
# --------------------------------------------------

add_notes "Spring Shell" \
  "Spring Shell Overview" \
  "Command-Line Application Architecture" \
  "Creating Shell Commands" \
  "Command Parameters and Options" \
  "Command Validation" \
  "Type Conversion" \
  "Interactive Shell Components" \
  "Shell Configuration and Customization" \
  "Testing Shell Commands" \
  "Packaging Spring Shell Applications"

# --------------------------------------------------
# 36 - Spring Web Flow
# --------------------------------------------------

add_notes "Spring Web Flow" \
  "Spring Web Flow Overview" \
  "Web Flow Architecture" \
  "Flow Definitions" \
  "States and Transitions" \
  "View States" \
  "Action States" \
  "Decision States" \
  "Flow Scope and Variable Scopes" \
  "Flow Persistence and Execution" \
  "Security in Web Flows" \
  "Testing Spring Web Flow Applications"

# --------------------------------------------------
# 37 - Spring Web Services
# --------------------------------------------------

add_notes "Spring Web Services" \
  "Spring Web Services Overview" \
  "SOAP Web Services Fundamentals" \
  "WSDL and XML Schema" \
  "Contract-First Web Services" \
  "Creating SOAP Endpoints" \
  "JAXB Marshalling and Unmarshalling" \
  "WebServiceTemplate" \
  "SOAP Fault Handling" \
  "WS-Security" \
  "SOAP Client Interceptors" \
  "Testing Spring Web Services"

# --------------------------------------------------
# Summary
# --------------------------------------------------

echo
echo "======================================"
echo "Spring Project Notes Generator"
echo "======================================"
echo "New notes:       $CREATED"
echo "Existing notes:  $SKIPPED"
echo "Missing folders: $MISSING"
echo "======================================"

if [[ "$APPLY" == false ]]; then
  echo
  echo "DRY-RUN: No files were modified."
  echo "Run with --apply to create the notes."
fi
