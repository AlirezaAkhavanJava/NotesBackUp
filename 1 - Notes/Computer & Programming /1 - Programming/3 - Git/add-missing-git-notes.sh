
#!/usr/bin/env bash

set -Eeuo pipefail

# --------------------------------------------------
# Git Missing Notes Generator
# Default: dry-run
# Apply:   ./add-missing-git-notes.sh --apply
# --------------------------------------------------

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
TAG="[[Git & Github]]"
APPLY=false

case "${1:-}" in
    "")
        ;;
    --apply)
        APPLY=true
        ;;
    -h|--help)
        echo "Usage: $0 [--apply]"
        echo "Default mode: dry-run"
        exit 0
        ;;
    *)
        echo "Unknown argument: $1"
        exit 1
        ;;
esac

# --------------------------------------------------
# Notes to create
# Format: "folder|note title"
# --------------------------------------------------

NOTES=(
    "01 - Git Configuration|Git Commit Signing"
    "01 - Git Configuration|Git SSH Signing"
    
    "03 - Commits & History|Git Blame"
    "03 - Commits & History|Git Show"
    "03 - Commits & History|Git Notes"

    "04 - Branches|Git Switch"

    "06 - Remotes & Collaboration|Git Credential Management"
    "06 - Remotes & Collaboration|Git Workflows"

    "07 - Undoing & Comparing Changes|Git Restore"
    "07 - Undoing & Comparing Changes|Git Clean"

    "09 - Git Ignore Rules|Git Attributes"

    "14 - Scripting & Automation|Git Hooks"

    "15 - Advanced Git Features|Git Submodules"
    "15 - Advanced Git Features|Git LFS"
    "15 - Advanced Git Features|Git Sparse Checkout"
    "15 - Advanced Git Features|Git Shallow Clones"
    "15 - Advanced Git Features|Git Partial Clones"
    "15 - Advanced Git Features|Git Archive"
    "15 - Advanced Git Features|Git Replace"
)

# --------------------------------------------------
# Find next available numeric prefix
# --------------------------------------------------

next_index_for_folder() {
    local dir="$1"
    local max=-1
    local file
    local number

    [[ -d "$dir" ]] || {
        echo 0
        return
    }

    while IFS= read -r file; do
        if [[ "$file" =~ ^([0-9]+)[[:space:]]*- ]]; then
            number=$((10#${BASH_REMATCH[1]}))

            if (( number > max )); then
                max=$number
            fi
        fi
    done < <(find "$dir" -maxdepth 1 -type f -name '*.md' -printf '%f\n')

    echo $((max + 1))
}

# --------------------------------------------------
# Check for an existing note by title
# --------------------------------------------------

note_exists() {
    local dir="$1"
    local title="$2"

    [[ -d "$dir" ]] || return 1

    find "$dir" -maxdepth 1 -type f \
        -iname "*${title}.md" -print -quit |
        grep -q .
}

# --------------------------------------------------
# Main
# --------------------------------------------------

declare -A next_index

CREATED=0
SKIPPED=0

echo
echo "Git Notes Generator"
echo "-------------------"
echo "Directory: $ROOT"

if [[ "$APPLY" == true ]]; then
    echo "Mode: APPLY"
else
    echo "Mode: DRY-RUN"
fi

echo

for entry in "${NOTES[@]}"; do

    folder="${entry%%|*}"
    title="${entry#*|}"

    dir="$ROOT/$folder"

    # Skip existing notes.
    if note_exists "$dir" "$title"; then
        echo "[SKIP] $folder / $title.md"
        ((SKIPPED += 1))
        continue
    fi

    # Initialize folder numbering.
    if [[ -z "${next_index[$folder]+set}" ]]; then
        next_index["$folder"]="$(next_index_for_folder "$dir")"
    fi

    number="${next_index[$folder]}"

    printf -v prefix "%02d" "$number"

    filename="$prefix - $title.md"
    filepath="$dir/$filename"

    # Advance numbering for the next note in this folder.
    next_index["$folder"]=$((number + 1))

    if [[ "$APPLY" == true ]]; then

        mkdir -p -- "$dir"

        if [[ -e "$filepath" ]]; then
            echo "[SKIP] File already exists: $filepath"
            ((SKIPPED += 1))
            continue
        fi

        # Atomic creation: never overwrite an existing file.
        if (set -o noclobber; printf '%s\n' "$TAG" > "$filepath"); then
            echo "[CREATED] $folder/$filename"
            ((CREATED += 1))
        else
            echo "[ERROR] Could not create: $filepath" >&2
            exit 1
        fi

    else
        echo "[WOULD CREATE] $folder/$filename"
        ((CREATED += 1))
    fi

done

echo
echo "-------------------"
echo "Summary"
echo "-------------------"
echo "New notes: $CREATED"
echo "Skipped:   $SKIPPED"

if [[ "$APPLY" == false ]]; then
    echo
    echo "Nothing was modified."
    echo "Run with --apply to create the notes."
else
    echo
    echo "Finished."
fi
