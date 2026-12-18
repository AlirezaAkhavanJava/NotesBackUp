

JavaFX is Java's toolkit for building desktop applications with graphical user interfaces (GUIs): windows, buttons, text fields, menus, charts, and animations. It replaced the older Swing and AWT toolkits as the recommended choice for new desktop projects. Its core idea is the **scene graph**, a tree of objects where every visible element (a button, a label, a layout container) is a node, and the whole tree is drawn inside a window. JavaFX also supports **CSS** for styling and **FXML**, an XML format for describing layouts separately from your Java logic. Since Java 11, JavaFX is no longer bundled with the JDK, so you add it as a dependency through Maven or Gradle. That is what we'll set up first.

## Part 1: The Core Vocabulary

Before writing code, it helps to know the five main building blocks:

- **Application**: the base class you extend. JavaFX calls its `start` method for you once the toolkit is ready. This is the entry point of every JavaFX program.
- **Stage**: the top-level window, the equivalent of a frame. The `primaryStage` passed to `start` is the main window.
- **Scene**: the content inside a Stage. A Scene holds the root node of the scene graph and sets the window's initial width and height.
- **Node**: any visible or logical element. Controls (`Button`, `Label`, `TextField`) and layouts (`VBox`, `HBox`, `GridPane`) are all Nodes.
- **Layout panes**: containers that arrange child nodes automatically. `VBox` stacks children vertically, `HBox` places them horizontally, and `GridPane` uses rows and columns.

The lifecycle of an Application runs in this order: `init()` (optional setup, not on the UI thread), `start(Stage)` (build your UI here), and `stop()` (cleanup when the app closes). All UI work happens on a single thread called the **JavaFX Application Thread**. Changing the UI from any other thread can cause errors, so background work must use `Platform.runLater(...)` to hand updates back to it.

## Part 2: Setting Up on Debian 13

You need a JDK and Maven. Open a terminal and install them:

```bash
sudo apt update
sudo apt install openjdk-21-jdk maven
```

`openjdk-21-jdk` provides the Java compiler and runtime, and `maven` is the build tool that will download JavaFX for you. Check the installation:

```bash
java -version
mvn -version
```

Both should report Java 21. Next, create the project folder with Maven's standard layout, where source code goes in `src/main/java` and resources such as FXML files go in `src/main/resources`:

```
hello-javafx/
├── pom.xml
└── src/
    └── main/
        ├── java/
        │   └── com/example/
        │       └── HelloApp.java
        └── resources/
            └── com/example/
```

### The pom.xml file

Create `pom.xml` in the project root:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<project xmlns="http://maven.apache.org/POM/4.0.0"
         xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
         xsi:schemaLocation="http://maven.apache.org/POM/4.0.0
                             https://maven.apache.org/xsd/maven-4.0.0.xsd">
    <modelVersion>4.0.0</modelVersion>

    <groupId>com.example</groupId>
    <artifactId>hello-javafx</artifactId>
    <version>1.0-SNAPSHOT</version>

    <properties>
        <maven.compiler.release>21</maven.compiler.release>
        <javafx.version>21.0.5</javafx.version>
    </properties>

    <dependencies>
        <dependency>
            <groupId>org.openjfx</groupId>
            <artifactId>javafx-controls</artifactId>
            <version>${javafx.version}</version>
        </dependency>
        <dependency>
            <groupId>org.openjfx</groupId>
            <artifactId>javafx-fxml</artifactId>
            <version>${javafx.version}</version>
        </dependency>
    </dependencies>

    <build>
        <plugins>
            <plugin>
                <groupId>org.openjfx</groupId>
                <artifactId>javafx-maven-plugin</artifactId>
                <version>0.0.8</version>
                <configuration>
                    <mainClass>com.example.HelloApp</mainClass>
                </configuration>
            </plugin>
        </plugins>
    </build>
</project>
```

Here is what each part does:

- `maven.compiler.release` tells the compiler to target Java 21, so your code uses that version's features and rules.
- `javafx.version` is a property you define once and reuse. To upgrade JavaFX later, you change only this line.
- `javafx-controls` provides the UI components: buttons, labels, text fields, and layouts.
- `javafx-fxml` provides FXML loading. We need it for Part 5, so including it now saves a step.
- `javafx-maven-plugin` adds the `javafx:run` command. The `mainClass` setting tells it which class contains `main`.

JavaFX has platform-specific native libraries. Maven selects the right ones for Linux automatically, so you don't need to do anything extra on Debian.

## Part 3: Your First Window

Create `src/main/java/com/example/HelloApp.java`:

```java
package com.example;

import javafx.application.Application;
import javafx.geometry.Insets;
import javafx.geometry.Pos;
import javafx.scene.Scene;
import javafx.scene.control.Button;
import javafx.scene.control.Label;
import javafx.scene.layout.VBox;
import javafx.stage.Stage;

public class HelloApp extends Application {

    @Override
    public void start(Stage stage) {
        // 1. Create the controls
        Label label = new Label("Hello, JavaFX!");
        Button button = new Button("Click me");

        // 2. Describe what happens on click (a lambda is a short inline function)
        button.setOnAction(event -> label.setText("You clicked the button!"));

        // 3. Put the controls into a layout: 10 pixels of spacing between children
        VBox root = new VBox(10, label, button);
        root.setAlignment(Pos.CENTER);
        root.setPadding(new Insets(20));

        // 4. Wrap the root in a Scene, 300 x 200 pixels
        Scene scene = new Scene(root, 300, 200);

        // 5. Configure the window and show it
        stage.setTitle("My First JavaFX App");
        stage.setScene(scene);
        stage.show();
    }

    public static void main(String[] args) {
        launch(args);
    }
}
```

Walking through the code:

- **`extends Application`** makes this class a JavaFX application. The toolkit creates the instance and calls `start` for you.
- **`start(Stage stage)`** is where the UI is built. JavaFX passes in an empty Stage, which is the window.
- **`new Label(...)` and `new Button(...)`** create the controls. Their text is set through the constructor.
- **`setOnAction(...)`** registers an event handler. JavaFX calls it when the button is activated. The lambda `event -> ...` receives an `ActionEvent`, which we ignore here.
- **`new VBox(10, label, button)`** creates a vertical layout with 10 pixels between the children. `VBox` positions them for you, so you never set coordinates by hand.
- **`setAlignment(Pos.CENTER)`** centers the children. **`setPadding(new Insets(20))`** adds 20 pixels of empty space around the edges.
- **`new Scene(root, 300, 200)`** sets the content and its size.
- **`stage.setTitle`, `setScene`, and `show`** configure the window. Nothing appears on screen until `show()` is called.
- **`main`** calls `launch(args)`, which starts the JavaFX runtime and then calls `start`. Even if you run the app from an IDE, `main` must exist.

Run it from the project folder:

```bash
mvn javafx:run
```

A window should appear. Click the button and the label changes.

## Part 4: Properties and Binding

JavaFX controls store their state in **properties**. A property is a value wrapped in an object that can notify listeners when it changes. This allows **binding**, where one value automatically follows another. Binding is one of the features that makes JavaFX pleasant to use.

Here is a small example. Add this to the `start` method before the `Scene` line, and import `javafx.scene.control.TextField`:

```java
TextField input = new TextField();
input.setPromptText("Type something...");

Label mirror = new Label();
mirror.textProperty().bind(input.textProperty());

root.getChildren().addAll(input, mirror);
```

- **`textProperty()`** returns the property object behind the text, not just the String. Calling `getText()` returns the value once, while the property keeps tracking changes.
- **`bind(...)`** makes the label's text always equal the input's text. You never write a listener, and the label updates each time you type.
- **`getChildren().addAll(...)`** adds nodes to the layout after it has been created. This is an alternative to passing children into the constructor.

Binding is a good example of JavaFX's design: you describe relationships, and the framework keeps the UI in sync with them.

## Part 5: Separating Layout with FXML and Controllers

For larger applications, mixing layout code with logic becomes hard to manage. JavaFX solves this with **FXML**, an XML file that describes the layout, and a **controller**, a Java class that handles the logic. The `@FXML` annotation connects the two.

Create `src/main/resources/com/example/main.fxml`:

```xml
<?xml version="1.0" encoding="UTF-8"?>
<?import javafx.scene.control.*?>
<?import javafx.scene.layout.*?>

<VBox xmlns="http://javafx.com/javafx/21"
      xmlns:fx="http://javafx.com/fxml/1"
      fx:controller="com.example.MainController"
      spacing="10" alignment="CENTER" prefWidth="320">
    <padding>
        <javafx.geometry.Insets top="20" right="20" bottom="20" left="20"/>
    </padding>

    <TextField fx:id="nameField" promptText="Your name"/>
    <Button text="Greet" onAction="#handleGreet"/>
    <Label fx:id="greetingLabel"/>
</VBox>
```

Here is what the FXML means:

- **`<?import ...?>`** lines tell the loader which classes the tags refer to, the same role as `import` in Java.
- **`xmlns` and `xmlns:fx`** are XML namespaces. `fx:` is the prefix for FXML-specific attributes such as `fx:controller` and `fx:id`.
- **`fx:controller="com.example.MainController"`** names the Java class that will handle this view. Its full package name is required.
- **`spacing`, `alignment`, and `prefWidth`** are properties set as attributes. They map directly to the Java methods `setSpacing`, `setAlignment`, and `setPrefWidth`.
- **`fx:id`** gives a node a name so the controller can access it. The name must match the field name in the controller.
- **`onAction="#handleGreet"`** connects the button's action to a method in the controller. The `#` means it is a method reference.

Now create the controller at `src/main/java/com/example/MainController.java`:

```java
package com.example;

import javafx.fxml.FXML;
import javafx.scene.control.Label;
import javafx.scene.control.TextField;

public class MainController {

    @FXML
    private TextField nameField;

    @FXML
    private Label greetingLabel;

    @FXML
    private void handleGreet() {
        String name = nameField.getText();
        greetingLabel.setText("Hello, " + name + "!");
    }
}
```

- **`@FXML`** is an annotation that tells the FXML loader to inject the matching node into the field. The loader matches the field name to the `fx:id` in the FXML file, so `nameField` links to `fx:id="nameField"`.
- **`@FXML` on a method** allows the FXML file to call it through `onAction="#handleGreet"`. The method must be non-static and have no required parameters.
- The controller contains no layout code. It only reads the input and updates the output, which keeps the logic easy to test and change.

Finally, update `HelloApp.java` so it loads the FXML instead of building the UI in code. Replace the `start` method with this version and add `import java.io.IOException;` and `import javafx.fxml.FXMLLoader;`:

```java
@Override
public void start(Stage stage) throws IOException {
    // Find main.fxml on the classpath and load it into a node tree
    FXMLLoader loader = new FXMLLoader(
            getClass().getResource("/com/example/main.fxml"));

    Scene scene = new Scene(loader.load(), 320, 200);

    stage.setTitle("Greeting App");
    stage.setScene(scene);
    stage.show();
}
```

- **`getClass().getResource(...)`** finds the FXML file in `src/main/resources`. The leading `/` means "start from the root of the classpath."
- **`new FXMLLoader(url)`** prepares the loader. Calling **`loader.load()`** reads the file, creates the controller, injects the `@FXML` fields, and returns the root node.
- **`throws IOException`** is needed because loading a file can fail. JavaFX's `start` method is allowed to declare it.

Run again with `mvn javafx:run`. Type a name, click Greet, and the label updates.

## Part 6: Styling with CSS

JavaFX supports CSS with its own properties, prefixed with `-fx-`. Create `src/main/resources/com/example/style.css`:

```css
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
    -fx-font-size: 16px;
}
```

- **`.root`** targets the top-level node, so its style applies to the whole scene.
- **`.button`** is a CSS class selector. JavaFX assigns this class to every Button by default.
- **`:hover`** is a pseudo-class that applies only while the mouse is over the button.
- **`-fx-background-radius`** rounds the corners, an example of a JavaFX-specific property.

To apply the stylesheet, add this line in `HelloApp.start` after creating the `Scene`:

```java
scene.getStylesheets().add(getClass().getResource("/com/example/style.css").toExternalForm());
```

`toExternalForm()` converts the resource URL into the string format the stylesheet list expects.




[[Java]]