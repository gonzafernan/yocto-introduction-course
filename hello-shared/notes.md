# Cross-Compiled C Application and Shared Library

## Toolchain
Bootlin `aarch64--glibc--stable-2026.08-1` (GCC 15.3.0, glibc), prefix `aarch64-linux-`.
The download, checksum and setup steps are in `commands.txt`.

## Cross-compilation
The Makefile uses the `CROSS_COMPILE` variable to define the toolchain. To build the project use `make`.

To build natively for the x86_64 host, set `CROSS_COMPILE` to empty:
```bash
$ make CROSS_COMPILE=
mkdir -p build
gcc -Wall -Wextra -O2 -c -o build/main.o main.c
gcc -Wall -Wextra -O2 -fPIC -c -o build/message.o message.c
gcc -Wl,-z,max-page-size=65536 -shared -o build/libmessage.so build/message.o
gcc -Wl,-z,max-page-size=65536 -o build/hello build/main.o -Lbuild -lmessage -Wl,-rpath,'$ORIGIN'

$ file build/hello
build/hello: ELF 64-bit LSB pie executable, x86-64, version 1 (SYSV), dynamically linked, interpreter /lib64/ld-linux-x86-64.so.2, BuildID[sha1]=99f4f46a1ea8c7665eb876ed68aa1dec17e3ab94, for GNU/Linux 3.2.0, not stripped
```

And to execute the binary:
```bash
$ ./build/hello
Hello from a shared library!
```

To clean the build artifacts `make clean`.

For ARM64, `make clean` first, since `make` doesn't rebuild when only the compiler changes.
`./cross-build.sh` does the clean ARM64 build and records it in `build.log`:
```bash
$ make clean
rm -rf build

$ CROSS_COMPILE=aarch64-linux- make
mkdir -p build
aarch64-linux-gcc -Wall -Wextra -O2 -c -o build/main.o main.c
aarch64-linux-gcc -Wall -Wextra -O2 -fPIC -c -o build/message.o message.c
aarch64-linux-gcc -Wl,-z,max-page-size=65536 -shared -o build/libmessage.so build/message.o
aarch64-linux-gcc -Wl,-z,max-page-size=65536 -o build/hello build/main.o -Lbuild -lmessage -Wl,-rpath,'$ORIGIN'

$ file build/hello build/libmessage.so
build/hello:         ELF 64-bit LSB pie executable, ARM aarch64, version 1 (SYSV), dynamically linked, interpreter /lib/ld-linux-aarch64.so.1, for GNU/Linux 3.7.0, not stripped
build/libmessage.so: ELF 64-bit LSB shared object, ARM aarch64, version 1 (SYSV), dynamically linked, not stripped
```

And of course if the binary is executed on the host it will fail as follows:
```bash
$ ./build/hello
bash: ./build/hello: cannot execute binary file: Exec format error
```

## Inspection of dynamic linkage
The following outputs are from the ARM64 build.

### Which NEEDED entry in hello records its dependency on your library?
The `NEEDED` entry `[libmessage.so]` records the dependency. It comes from `-lmessage` in the link
command, and since `libmessage.so` has no `SONAME`, the linker stores its file name:
```bash
$ aarch64-linux-readelf -d build/hello

Dynamic section at offset 0xfd70 contains 30 entries:
  Tag        Type                         Name/Value
 0x0000000000000001 (NEEDED)             Shared library: [libmessage.so]
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]
 0x000000000000000f (RPATH)              Library rpath: [$ORIGIN]
 0x000000000000000c (INIT)               0x5d8
 0x000000000000000d (FINI)               0x7d4
 0x0000000000000019 (INIT_ARRAY)         0x1fd60
 0x000000000000001b (INIT_ARRAYSZ)       8 (bytes)
 0x000000000000001a (FINI_ARRAY)         0x1fd68
 0x000000000000001c (FINI_ARRAYSZ)       8 (bytes)
 0x0000000000000004 (HASH)               0x258
 0x000000006ffffef5 (GNU_HASH)           0x298
 0x0000000000000005 (STRTAB)             0x3a8
 0x0000000000000006 (SYMTAB)             0x2b8
 0x000000000000000a (STRSZ)              177 (bytes)
 0x000000000000000b (SYMENT)             24 (bytes)
 0x0000000000000015 (DEBUG)              0x0
 0x0000000000000003 (PLTGOT)             0x1ff90
 0x0000000000000002 (PLTRELSZ)           120 (bytes)
 0x0000000000000014 (PLTREL)             RELA
 0x0000000000000017 (JMPREL)             0x560
 0x0000000000000007 (RELA)               0x4a0
 0x0000000000000008 (RELASZ)             192 (bytes)
 0x0000000000000009 (RELAENT)            24 (bytes)
 0x0000000000000018 (BIND_NOW)
 0x000000006ffffffb (FLAGS_1)            Flags: NOW PIE
 0x000000006ffffffe (VERNEED)            0x470
 0x000000006fffffff (VERNEEDNUM)         1
 0x000000006ffffff0 (VERSYM)             0x45a
 0x000000006ffffff9 (RELACOUNT)          4
 0x0000000000000000 (NULL)               0x0
```

### Where is `print_message` undefined, and where is it defined?
The `print_message` function is undefined in hello binary and defined in libmessage.so:
```bash
$ aarch64-linux-readelf -s build/hello | grep print_message
     6: 0000000000000000     0 FUNC    GLOBAL DEFAULT  UND print_message
    75: 0000000000000000     0 FUNC    GLOBAL DEFAULT  UND print_message

$ aarch64-linux-readelf -s build/libmessage.so | grep print_message
     8: 00000000000005d0    12 FUNC    GLOBAL DEFAULT   11 print_message
    63: 00000000000005d0    12 FUNC    GLOBAL DEFAULT   11 print_message
```

### Which library supplies the C output routine used by `message.c`?
Regarding the output used by libmessage, in `message.c` `printf` is used, but when looking into the binary it's not there. We can see the compiler is replacing it with `puts` from libc:

```bash
$ aarch64-linux-readelf -s build/libmessage.so | grep printf

$ aarch64-linux-readelf -s build/libmessage.so | grep puts
     6: 0000000000000000     0 FUNC    GLOBAL DEFAULT  UND puts@GLIBC_2.17 (2)
    65: 0000000000000000     0 FUNC    GLOBAL DEFAULT  UND puts@GLIBC_2.17
```

We can validate this by adding the flag `-fno-builtin` to the compilation:
```bash
$ make CROSS_COMPILE=aarch64-linux- CFLAGS="-Wall -Wextra -O2 -fno-builtin"
mkdir -p build
aarch64-linux-gcc -Wall -Wextra -O2 -fno-builtin -c -o build/main.o main.c
aarch64-linux-gcc -Wall -Wextra -O2 -fno-builtin -fPIC -c -o build/message.o message.c
aarch64-linux-gcc -Wl,-z,max-page-size=65536 -shared -o build/libmessage.so build/message.o
aarch64-linux-gcc -Wl,-z,max-page-size=65536 -o build/hello build/main.o -Lbuild -lmessage -Wl,-rpath,'$ORIGIN'

$ aarch64-linux-readelf -W --dyn-syms build/libmessage.so | grep printf
     7: 0000000000000000     0 FUNC    GLOBAL DEFAULT  UND printf@GLIBC_2.17 (2)
```

We can also see libc as needed in libmessage (regular build, without `-fno-builtin`):
```bash
$ aarch64-linux-readelf -d build/libmessage.so | grep NEEDED
 0x0000000000000001 (NEEDED)             Shared library: [libc.so.6]

$ aarch64-linux-readelf -V build/libmessage.so

Version symbols section '.gnu.version' contains 9 entries:
 Addr: 0x0000000000000346  Offset: 0x00000346  Link: 3 (.dynsym)
  000:   0 (*local*)       0 (*local*)       0 (*local*)       1 (*global*)
  004:   2 (GLIBC_2.17)    1 (*global*)      2 (GLIBC_2.17)    1 (*global*)
  008:   1 (*global*)

Version needs section '.gnu.version_r' contains 1 entry:
 Addr: 0x0000000000000358  Offset: 0x00000358  Link: 4 (.dynstr)
  000000: Version: 1  File: libc.so.6  Cnt: 1
  0x0010:   Name: GLIBC_2.17  Flags: none  Version: 2
```

The `(2)` in `puts@GLIBC_2.17 (2)` points to `Version: 2`, which is required from
`File: libc.so.6`, so `puts` is supplied by libc.

### How will the runtime dynamic loader find libmessage.so after the two files are copied to another machine?

The binary has an `RPATH` entry, added by `-Wl,-rpath,'$ORIGIN'` at link time:
```bash
$ aarch64-linux-readelf -d build/hello | grep RPATH
 0x000000000000000f (RPATH)              Library rpath: [$ORIGIN]
```

The dynamic loader expands `$ORIGIN` to the directory containing the executable, and searches
`RPATH` before the system directories. So as long as `hello` and `libmessage.so` are
copied to the same directory, the library is found, wherever that directory is.

I chose `$ORIGIN` over `LD_LIBRARY_PATH` because it needs no environment setup on the target and
doesn't bake in any absolute path from the host.

## Run on ARM64 hardware
When the binaries are copied into the Raspberry Pi 5 and executed there:
```bash
$ scp build/hello build/libmessage.so ggf@rpi:~/hello-shared/
hello                                                                    100%   69KB 572.4KB/s   00:00
libmessage.so                                                            100%   68KB   1.3MB/s   00:00

$ ssh rpi '~/hello-shared/hello'
Hello from a shared library!
```

## Problems solved
Page size: the Raspberry Pi 5 kernel (`rpi-2712`) uses 16 KiB memory pages
(`getconf PAGESIZE` returns `16384`), but the Bootlin toolchain aligns segments to 4 KiB by
default, so the first build crashed with `Segmentation fault`. The Makefile fixes it with
`-Wl,-z,max-page-size=65536`: 64 KiB alignment works with 4, 16 and 64 KiB pages.
