

C is a small, fast programming language created by Dennis Ritchie at Bell Labs around 1972, built so that the Unix operating system could be written in something higher-level than assembly. Fifty years later, it is still underneath almost everything you use: operating system kernels, databases, language runtimes, network stacks. Learning it shows you what your computer is really doing when you write higher-level code.

For a Java developer, C is especially useful. The JVM that runs your Spring Boot app is mostly written in C++ and C. PostgreSQL is written in C. Linux, nginx, Redis, OpenSSL: all C. Knowing C explains things Java deliberately hides from you.

## The problem C was solving

Before C, you had two choices:

- **Assembly**: total control, but every CPU family has its own instruction set. Programs had to be rewritten for each machine.
- **High-level languages of the time** (like Fortran or COBOL): portable, but too far from the hardware to write an operating system in.

C's answer was a middle path. It gives you variables, functions, and loops like a high-level language, but it maps almost directly onto what the CPU does. A C compiler turns your code into machine instructions with very little in between, and the same source can be recompiled for different processors.

## What makes C, C

**1. It compiles to native machine code.**  
Java compiles to bytecode, which the JVM interprets and JIT-compiles at runtime. C compiles straight to instructions for your specific CPU. There is no virtual machine and no runtime to start up. The program is just a binary the OS loads and runs.

```c
#include <stdio.h>

int main(void) {
    printf("Hello, world\n");
    return 0;
}
```

You compile this with `gcc hello.c -o hello` and get a standalone executable. Nothing else needs to be installed to run it.

**2. You manage memory yourself.**  
In Java, you write `new Object()` and the garbage collector frees it later. In C, you ask for memory and you must give it back:

```c
#include <stdlib.h>

int *numbers = malloc(10 * sizeof(int)); // ask for room for 10 ints
numbers[0] = 42;
free(numbers);                           // you must release it
```

Forget `free` and you leak memory. Use the memory after `free` and you get undefined behavior, often a crash, sometimes a security hole. This is the price of C's speed and predictability: no garbage collector pauses, and you decide exactly when memory is allocated and released.

**3. Pointers let you work with addresses directly.**  
Every variable lives at some address in memory. A pointer is a variable that holds an address:

```c
int x = 7;
int *p = &x;   // p holds the address of x
*p = 9;        // follow the address and change what's there; x is now 9
```

Java has references, which feel similar, but you can never see or do arithmetic on the actual address. In C you can, which is exactly what you need to write an OS, a device driver, or a data structure with no overhead. It is also how most C bugs happen.

**4. It is small and has very little built in.**  
There are no classes, no exceptions, no generics, no built-in strings or collections. A "string" is just an array of characters ending in a zero byte. The language fits in your head, but you build many things yourself that Java gives you for free.

**5. It does very little to protect you.**  
C will happily let you read past the end of an array or use a freed pointer. It assumes you know what you're doing. That makes it fast and flexible, and it's why memory-safety bugs in C and C++ code remain a major source of security vulnerabilities.

## Why it still matters

**It's the language of systems.** Operating systems, embedded devices, firmware, game engines, and databases need tight control over memory and performance. C (and C++) dominate there.

**It's the common interface between languages.** Nearly every language can call C code. Java does it through JNI, Python through C extensions, and so on. If a library has to work everywhere, it's usually written in C.

**It teaches you how computers work.** Stack versus heap, how arrays sit in memory, what a pointer is, why passing a large struct by value is slow: these are concrete in C and abstract everywhere else. Understanding them makes you a better programmer in any language.

**It explains Java's design.** When you learn what C makes you do by hand, Java's choices make sense: garbage collection exists because manual `free` is error-prone; bounds-checked arrays exist because buffer overflows are dangerous; references instead of pointers exist to prevent a whole class of bugs. Java's trade-off is some speed and control in exchange for safety and productivity.

## C vs. Java at a glance

||C|Java|
|---|---|---|
|Runs as|Native machine code|Bytecode on the JVM|
|Memory|Manual (`malloc`/`free`)|Garbage collected|
|Pointers|Raw addresses, arithmetic allowed|References only|
|Safety|Almost none; you're trusted|Bounds checks, exceptions|
|Abstractions|Functions and structs|Classes, interfaces, generics|
|Typical use|OS, embedded, databases, runtimes|Enterprise back-ends, Android, services|

## The honest trade-off

C isn't "better" or "worse" than Java. It's a different bargain. You get maximum speed, minimal overhead, and full control, and in return you take responsibility for correctness and safety. For a back-end web service, Java and Spring Boot are the more productive choice. For the layers beneath that service, C is what's doing the work.

## Where to go next

The natural order for learning C is:

1. How a C program is compiled and run (source, compiler, linker, executable)
2. Types, variables, and how data is laid out in memory
3. Functions and control flow
4. Arrays and strings (which are really pointers in disguise)
5. Pointers in depth
6. Dynamic memory with `malloc` and `free`
7. Structs and building your own data structures

Say the word and I'll teach the first of those, how a C program goes from text file to running executable, since everything else builds on it.



[[C]]
