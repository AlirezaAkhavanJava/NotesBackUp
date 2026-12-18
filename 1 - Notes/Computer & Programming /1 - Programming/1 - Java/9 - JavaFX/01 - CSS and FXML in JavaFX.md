

Every JavaFX app has three layers: Java code that defines behavior, FXML that describes the structure of the screen, and CSS that controls how it looks. CSS and FXML let you keep the last two out of your Java code. FXML answers "what is on the screen and how is it arranged?" and CSS answers "what does it look like?" The Java controller is then left with the job of responding to user actions. In this lesson you'll learn each one, then combine them into a small login form.

## Part 1: CSS in JavaFX

### How JavaFX CSS differs from web CSS

JavaFX uses a subset of CSS with a few important differences:

- **Properties start with `-fx-`.** You write `-fx-background-color` where a web page would use `background-color`. The prefix tells JavaFX that the property belongs to its own styling system.
- **There are no margins.** Spacing inside a control comes from `-fx-padding`, and spacing between controls comes from the layout pane's `spacing`, `hgap`, or `vgap` values.
- **Layouts aren't styled by position.** You don't place elements with CSS. Layout panes such as `VBox` and `GridPane` handle positioning, and CSS only changes appearance.

### Selectors

A selector says which nodes a rule applies to. JavaFX supports four main kinds:

- **Class selectors** (`.button`) match every node with that style class. Each JavaFX control already has a default class name: `Button` becomes `.button`, `TextField` becomes `.text-field`, `GridPane` becomes `.grid-pane`. The rule is to take the class name, convert it to lowercase, and put a hyphen between words.
- **ID selectors** (`#loginButton`) match exactly one node with that `id`. You set the id with `setId(...)` in Java or with `fx:id` in FXML.
- **Pseudo-classes** (`:hover`, `:pressed`, `:focused`, `:disabled`) match a node in a particular state. For example, `.button:hover` styles a button only while the mouse is over it.
- **Descendant selectors** (`.login-form .label`) match a node only when it sits inside another node with the given class. The space between the two selectors is what makes it a descendant rule.

### Common properties

These are the properties you'll use most often:

- `-fx-background-color` sets the fill color behind a node.
- `-fx-text-fill` sets the color of text in a `Labeled` control, such as a `Label` or `Button`, and in text inputs.
- `-fx-font-size`, `-fx-font-weight`, and `-fx-font-family` control the typography.
- `-fx-padding` sets the space inside the node's edges.
- `-fx-border-color`, `-fx-border-width`, and `-fx-border-radius` draw the border.
- `-fx-background-radius` rounds the corners of the background.
- `-fx-effect` adds effects such as shadows. For example, `dropshadow(gaussian, rgba(0,0,0,0.3), 8, 0, 0, 2)` draws a soft shadow.

### An example stylesheet

Create `src/main/resources/com/example/style.css`:

```css
/* Comments use the same /* ... */ syntax as in web CSS */

.root {
    -fx-background-color: #f4f6f8;
    -fx-font-family: "Sans";
}

.button {
    -fx-background-color: #2b7de9;
    -fx-text-fill: white;
    -fx-background-radius: 6;
}

.button:hover {
    -fx-background-color: #1f63bd;
}

.label {
    -fx-font-size: 14px;
    -fx-text-fill: #333333;
}
```

- **`.root`** is a built-in class that JavaFX gives to the top-level node of a scene. Styling it sets the background of the whole window.
- **`.button`** applies a blue background and white text to every button. The `-fx-background-radius` value of `6` rounds the corners by 6 pixels.
- **`.button:hover`** overrides only the background color, and only while the cursor is over the button. Because it is more specific than `.button`, it wins when both rules apply.
- **`.label`** sets the font size and text color for every label. Writing `#333333` instead of `#333` is fine, since JavaFX accepts both.

### Three ways to apply a stylesheet

You can connect CSS to your interface in three ways:

1. **In Java**, add the file to the scene:
    
    ```java
    scene.getStylesheets().add(getClass().getResource("/com/example/style.css").toExternalForm());
    ```
    
    This is what we did in the earlier lesson. The `getStylesheets()` method returns a list, so you can add several files. `toExternalForm()` converts the resource URL into a string.
    
2. **In FXML**, add a `stylesheets` attribute to the root element. We'll see this in Part 2.
3. **On a single node**, set inline styles or style classes:
    
    ```java
    label.setStyle("-fx-text-fill: red;");   // inline style, applies only to this node
    button.getStyleClass().add("danger");    // adds a class to this node
    ```
    
    Inline styles are useful for quick tests, but they are hard to maintain. Keeping styles in a stylesheet is usually cleaner.
    

### How conflicts are resolved

When more than one rule matches the same node, JavaFX applies these rules in order:

- An inline style (`setStyle`) beats everything in a stylesheet.
- An ID selector (`#loginButton`) beats a class selector (`.button`).
- A class selector beats the default look of the control.
- When two rules are equally specific, the one that appears later in the stylesheet wins.

This is why the `:hover` rule in the example above overrides the base `.button` rule without any extra work.

### Debugging styles

JavaFX doesn't have built-in browser-style developer tools. If a style doesn't appear, check the spelling of the class name, check that the file path is correct, and check that the property starts with `-fx-`. A silent typo is the most common cause. A third-party tool called ScenicView can also show the scene graph and each node's applied styles while the app runs.

## Part 2: FXML

### What FXML is

FXML is XML that describes an object tree. Each tag corresponds to a Java class, so `<Button>` creates a `Button`. Each attribute corresponds to a setter method, so `text="Log in"` calls `setText("Log in")`. A nested tag sets a property whose value is itself an object. The loader reads the file from top to bottom and builds the same scene graph you could have built in Java.

FXML has a few benefits. Designers and developers can work on the layout separately from the logic. The layout is easy to read at a glance. Tools such as Scene Builder can edit it visually.

### The basic rules

- The root element is the top-level node, such as a `GridPane` or `VBox`.
- Every class you use must be declared with an `<?import ...?>` processing instruction at the top, or referred to by its full name. Wildcards like `<?import javafx.scene.control.*?>` are common.
- Attributes set simple values such as strings, numbers, and booleans. JavaFX converts them to the right type. For example, `spacing="10"` becomes a `double`.
- Nested elements set complex values. For a padding object, write `<padding><Insets top="20" .../></padding>`.

### Special attributes you need to know

FXML defines a set of attributes with the `fx:` prefix. The prefix belongs to the FXML namespace, which is declared on the root with `xmlns:fx="http://javafx.com/fxml/1"`. These are the most useful:

- **`fx:controller`** names the controller class. It is written with the full package name, such as `com.example.LoginController`, and it belongs on the root element.
- **`fx:id`** gives a node a name. The loader injects the node into the controller field with the same name, and it also sets the node's id, so you can target it in CSS with `#name`.
- **`fx:root`** is used when a custom component is itself the root. It lets one FXML file define a reusable component that extends a layout class.
- **`fx:define`** declares an object that you can reuse elsewhere in the file, often a shared constant or a reusable `ToggleGroup`.
- **`fx:include`** inserts another FXML file as a component, which helps split large screens into parts.

Other special prefixes are also worth knowing:

- **`@`** resolves a relative resource path against the FXML file's location. For example, `@login.css` points to a file in the same folder, and `@images/logo.png` points to a subfolder.
- **`%`** marks a string that should be looked up in a resource bundle. This is how you add translations, and it requires passing a `ResourceBundle` to the loader.
- **`on...` attributes** connect events to controller methods. `onAction="#handleLogin"` runs the `handleLogin` method when the button is activated, and `onKeyPressed` works the same way for keyboard events. The `#` means "method reference."

### Attached properties

Some properties belong to a layout pane, not to the child. `GridPane` needs to know where each child goes, so it provides the attached properties `GridPane.columnIndex`, `GridPane.rowIndex`, `GridPane.columnSpan`, and `GridPane.rowSpan`. In FXML you write them as attributes on the child, with the class name in front. This is the FXML version of the static method `GridPane.setColumnIndex(child, 1)`.

### An example: a login form

Create `src/main/resources/com/example/login.fxml`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?import javafx.geometry.Insets?>
<?import javafx.scene.control.*?>
<?import javafx.scene.layout.*?>

<GridPane xmlns="http://javafx.com/javafx/21"
          xmlns:fx="http://javafx.com/fxml/1"
          fx:controller="com.example.LoginController"
          stylesheets="@login.css"
          styleClass="login-form"
          hgap="10" vgap="10">

    <padding>
        <Insets top="20" right="20" bottom="20" left="20"/>
    </padding>

    <Label text="Username:"
           GridPane.columnIndex="0" GridPane.rowIndex="0"/>
    <TextField fx:id="usernameField" promptText="e.g. jane"
               GridPane.columnIndex="1" GridPane.rowIndex="0"/>

    <Label text="Password:"
           GridPane.columnIndex="0" GridPane.rowIndex="1"/>
    <PasswordField fx:id="passwordField"
                   GridPane.columnIndex="1" GridPane.rowIndex="1"/>

    <Button fx:id="loginButton" text="Log in" defaultButton="true"
            onAction="#handleLogin"
            GridPane.columnIndex="1" GridPane.rowIndex="2"/>

    <Label fx:id="messageLabel" styleClass="message"
           GridPane.columnIndex="0" GridPane.rowIndex="3"
           GridPane.columnSpan="2"/>
</GridPane>
```

Here is what each part does:

- The two `<?import?>` lines bring in the classes used below. `Insets` is needed for the padding, and the wildcards cover the controls and the `GridPane` layout.
- `xmlns` sets the default namespace, and `xmlns:fx` gives access to the `fx:` attributes. The version number `21` in the URL matches the JavaFX version you are using.
- `fx:controller` links this view to `LoginController`. The loader creates an instance of that class when it loads the file.
- `stylesheets="@login.css"` attaches the stylesheet directly to the view, so the CSS file travels with the screen. The `@` means the file is found in the same folder as the FXML.
- `styleClass="login-form"` adds a class to the root, which the CSS can use as a hook for the whole form.
- `hgap` and `vgap` set the horizontal and vertical spacing between grid cells.
- The `<padding>` element sets the padding around the whole grid using a nested `Insets` object.
- Each control has `GridPane.columnIndex` and `GridPane.rowIndex` to place it in the grid. The `messageLabel` uses `columnSpan="2"` so it stretches across both columns.
- `fx:id` names on the text fields, the button, and the label let the controller access them.
- `defaultButton="true"` makes the button respond when the user presses Enter, which is a common expectation for login forms.
- `onAction="#handleLogin"` connects the button click to the controller method.

### The controller

Create `src/main/java/com/example/LoginController.java`:

```java
package com.example;

import javafx.fxml.FXML;
import javafx.scene.control.Button;
import javafx.scene.control.Label;
import javafx.scene.control.PasswordField;
import javafx.scene.control.TextField;

public class LoginController {

    @FXML private TextField usernameField;
    @FXML private PasswordField passwordField;
    @FXML private Button loginButton;
    @FXML private Label messageLabel;

    @FXML
    public void initialize() {
        messageLabel.setText("Enter your details.");
    }

    @FXML
    private void handleLogin() {
        String user = usernameField.getText().trim();
        String pass = passwordField.getText();

        if (user.isEmpty() || pass.isEmpty()) {
            messageLabel.setText("Please fill in both fields.");
            return;
        }

        messageLabel.setStyle("-fx-text-fill: #27ae60;");
        messageLabel.setText("Welcome, " + user + "!");
    }
}
```

- **`@FXML` on a field** tells the loader to inject the node with the matching `fx:id`. The field names must match the `fx:id` values exactly, including capitalization.
- **`initialize()`** is called automatically after the loader has injected all the fields. This is the right place to set starting values, because the fields are guaranteed to exist here, but they aren't yet guaranteed to exist in the constructor.
- **`handleLogin()`** is called when the button is clicked. Its name matches `onAction="#handleLogin"` in the FXML. It can be private, since the loader accesses it through reflection.
- The `trim()` call removes leading and trailing spaces, and `isEmpty()` checks whether anything was typed.
- `setStyle` changes the message color to green on success. This is an inline style, which is fine for a one-off change like this. If you needed it in many places, you'd add a CSS class instead.

This example checks only that the fields are not empty. Real authentication must happen on a server, and you'll learn that when you connect this to Spring Boot.

### Loading the view

Your `HelloApp` class already loads an FXML file. Change its `start` method so it points to the new file and adds the stylesheet from before. You can delete `style.css` from the scene code because the FXML now handles it.

```java
@Override
public void start(Stage stage) throws IOException {
    FXMLLoader loader = new FXMLLoader(
            getClass().getResource("/com/example/login.fxml"));

    Scene scene = new Scene(loader.load());   // size comes from the layout's preferred size

    stage.setTitle("Login");
    stage.setScene(scene);
    stage.show();
}
```

`new Scene(loader.load())` uses the root's preferred size, so you don't need to pass width and height. The `loader.load()` call reads the FXML, creates the controller, injects the fields, and returns the root node.

Run the app with `mvn javafx:run`. Leave the fields empty and click Log in to see the warning in red text. Fill both fields and click again to see the green welcome message.

## Part 3: Putting CSS and FXML together

Here is how the pieces cooperate in the login example:

- **FXML** creates the controls, arranges them in a grid, and gives them names.
- **CSS** changes the appearance using classes and ids from the FXML. The `#loginButton` rule works because the FXML assigned `fx:id="loginButton"`, and the `.message` rule works because the FXML set `styleClass="message"`.
- **The controller** responds to user actions and changes the content of the screen.

This separation is valuable. You can redesign the colors by editing only `login.css`, and you can rearrange the layout by editing only `login.fxml`. The Java logic stays the same as long as the `fx:id` names and method names still match.

## Part 4: Common mistakes

These are the errors beginners hit most often:

- **`NullPointerException` in the controller.** This usually means an `@FXML` field name doesn't match its `fx:id`, or the FXML file did not set `fx:controller`. Check both spellings.
- **`LoadException` mentioning a missing class.** Either the `<?import?>` line is missing, or the `fx:controller` value has the wrong package name.
- **Styles don't apply.** Check the class name, the `-fx-` prefix, and the stylesheet path. An `@` path must be relative to the FXML file, and a path starting with `/` is relative to the classpath root.
- **The method reference doesn't work.** The method must have the exact name in the `on...` attribute, and it must be annotated `@FXML`. It can take no parameters, or it can take one `ActionEvent` parameter.
- **A layout looks wrong.** Look at the `GridPane` indexes first. Two nodes with the same `columnIndex` and `rowIndex` overlap, and an index you skipped leaves a gap.
- **Namespace version mismatch.** The `xmlns` URL should match your JavaFX version. Using `javafx/21` with a much older library can cause confusing failures.



[[Java]]