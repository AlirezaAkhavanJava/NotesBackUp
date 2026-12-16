
#!/usr/bin/env bash

set -euo pipefail

ROOT="$PWD"

if [[ "$(basename "$ROOT")" != "8 - Java Swing" ]]; then
    echo "Error: Run this script inside the 8 - Java Swing directory."
    exit 1
fi

create_note() {
    local folder="$1"
    local note="$2"

    mkdir -p "$ROOT/$folder"

    local file="$ROOT/$folder/$note.md"

    if [[ ! -f "$file" ]]; then
        printf '[[Swing]]\n' > "$file"
        echo "Created: $folder/$note.md"
    else
        echo "Skipped existing: $folder/$note.md"
    fi
}

create_folder_notes() {
    local folder="$1"
    shift

    mkdir -p "$ROOT/$folder"

    for note in "$@"; do
        create_note "$folder" "$note"
    done
}

# Root
create_note "." "00 - Java Swing Overview"

# 00 - Fundamentals
create_folder_notes "00 - Fundamentals" \
    "00 - Introduction to Swing" \
    "01 - Swing Architecture" \
    "02 - AWT vs Swing" \
    "03 - Swing Application Lifecycle" \
    "04 - EDT and Thread Safety"

# 01 - Windows and Containers
create_folder_notes "01 - Windows and Containers" \
    "00 - JFrame" \
    "01 - JDialog" \
    "02 - JPanel" \
    "03 - JComponent"

# 02 - Components
create_folder_notes "02 - Components" \
    "00 - JLabel" \
    "01 - JButton" \
    "02 - JTextField and JPasswordField" \
    "03 - JTextArea" \
    "04 - JCheckBox and JRadioButton" \
    "05 - JComboBox" \
    "06 - JList" \
    "07 - JTable" \
    "08 - JMenuBar and JMenu" \
    "09 - JScrollPane"

# 03 - Layout Managers
create_folder_notes "03 - Layout Managers" \
    "00 - Introduction to Layout Managers" \
    "01 - FlowLayout" \
    "02 - BorderLayout" \
    "03 - GridLayout" \
    "04 - BoxLayout" \
    "05 - GridBagLayout" \
    "06 - CardLayout"

# 04 - Event Handling
create_folder_notes "04 - Event Handling" \
    "00 - Event Handling Fundamentals" \
    "01 - ActionListener" \
    "02 - MouseListener" \
    "03 - KeyListener" \
    "04 - ItemListener" \
    "05 - Adapter Classes"

# 05 - Models and Data
create_folder_notes "05 - Models and Data" \
    "00 - Swing Models" \
    "01 - ListModel and DefaultListModel" \
    "02 - TableModel and DefaultTableModel" \
    "03 - Document Model"

# 06 - Styling and Customization
create_folder_notes "06 - Styling and Customization" \
    "00 - Look and Feel" \
    "01 - UIManager" \
    "02 - Borders and Icons" \
    "03 - Custom Painting"

# 07 - Advanced Swing
create_folder_notes "07 - Advanced Swing" \
    "00 - SwingWorker" \
    "01 - Custom Components" \
    "02 - Drag and Drop" \
    "03 - Keyboard Bindings" \
    "04 - Swing and MVC"

echo
echo "Java Swing folder structure created successfully."
