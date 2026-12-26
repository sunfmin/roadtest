///|
/// Lets a real copy finish in the scratch directory before changing one
/// thing about it, as a faulty file system or an app with a file open.
async fn Bench::after_copy(self : Bench, line : String) -> Unit {
  @fs.write_text(
    "\{self.root}/bin/ditto",
    "#!/bin/sh\nset -eu\n/usr/bin/ditto \"$@\"\nfor to; do :; done\nf=\"$to/deep/notes\"\nif test -f \"$f\"; then\n\{line}\nfi\n",
    create_mode=CreateOrTruncate,
    permission=0o755,
  )
}

///|
async fn copy_loss(setup : String, lose : String) -> Unit {
  with_bench(async fn(bench) {
    assert_eq(bench.sh("f='\{notes}'; \{setup} && echo ready"), "ready\n")
    let before = bench.home()
    bench.after_copy(lose)
    let (_, answer) = bench.tell(aside)
    assert_true(
      answer.stringify().contains("is not the same as it"),
      msg=answer.stringify(),
    )
    assert_eq(bench.home(), before)
    assert_eq(bench.undo(), 0)
  })
}

///|
async test "a copy with a changed extended attribute of the same size is refused" {
  copy_loss(
    "xattr -w com.example.note first \"$f\"", "xattr -w com.example.note other \"$f\"",
  )
}

///|
async test "a copy that lost a file flag is refused" {
  copy_loss("chflags hidden \"$f\"", "chflags nohidden \"$f\"")
}

///|
async test "a copy that lost an access control list is refused" {
  copy_loss("chmod +a 'everyone allow read' \"$f\"", "chmod -N \"$f\"")
}

///|
async test "two independent files are not a copy of two hard links" {
  copy_loss(
    "ln \"$f\" \"$f.link\"", "cp -p \"$f\" \"$f.other\"; mv \"$f.other\" \"$f.link\"",
  )
}

///|
async test "a directory entry named .DS_Store is also part of the copy" {
  copy_loss(
    "echo mine > \"$(dirname \"$f\")/.DS_Store\"", "echo changed > \"$to/deep/.DS_Store\"",
  )
}

///|
async test "an external hard link is not an independent backup" {
  copy_loss("ln \"$f\" outside", "true")
}

///|
async test "a package whose transfer loses hard links cannot replace the app" {
  with_bench(async fn(bench) {
    let before = bench.home()
    // Sign the fixture again after adding a second name for a resource.
    let ready = bench.sh(
      "cd new/Example.app/Contents/Resources; ln 'what is new.txt' second && /usr/bin/codesign -f -s - ../.. && echo ready",
    )
    assert_eq(ready, "ready\n")
    bench.refused(bench.install_new()) |> ignore
    assert_eq(bench.home(), before)
    assert_eq(bench.undo(), 0)
  })
}

///|
async test "the root of a managed sandbox stays with the system" {
  with_bench(async fn(bench) {
    let container = "Library/Containers/com.example.app"
    bench.sh(
      "mkdir -p home/\{container}/Data; echo managed > home/\{container}/.com.apple.containermanagerd.metadata.plist",
    )
    |> ignore
    bench.project_file(
      bench_project.replace(old="~/.example", new="~/\{container}"),
    )
    let before = bench.home()
    bench.refused(aside) |> ignore
    assert_eq(bench.home(), before)
  })
}

///|
async test "a walk preserves the original inode and metadata and awkward file names" {
  with_bench(async fn(bench) {
    let extra = "\{bench.root}/home/.example/-a 'b'\nnext"
    @fs.write_text(extra, "mine", create_mode=CreateNew)
    let read = "stat -f '%i %l %f' '\{notes}'; xattr -p com.example.note '\{notes}'; ls -lden '\{notes}'"
    let before = bench.sh(
      "set -e; f='\{notes}'; ln \"$f\" \"$f.link\"; chmod +a 'everyone allow read' \"$f\"; chflags hidden \"$f\"; xattr -w com.example.note mine \"$f\"; \{read}",
    )
    assert_true(before.contains("allow read") && before.contains("mine"))
    bench.did(aside) |> ignore
    assert_false(@fs.exists(extra))
    assert_eq(bench.undo(), 0)
    assert_eq(bench.sh(read), before)
    assert_eq(@fs.read_text(extra), "mine")
  })
}
