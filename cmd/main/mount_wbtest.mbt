///|
/// An empty file and a stand-in that records which scratch path was
/// attached. Nothing here mounts a volume.
async fn Bench::image_on_bench(self : Bench) -> Array[String] {
  let file = "\{self.root}/home/package.dmg"
  @fs.write_text(file, "", create_mode=CreateNew)
  self.on_call(
    "hdiutil",
    0,
    (
      #|case "$1" in
      #|  attach)
      #|    test "$2 $3 $4 $5" = "-nobrowse -readonly -noautoopen -mountpoint"
      #|    if test -e "$HOME/unreadable"; then echo "bad image" >&2; exit 1; fi
      #|    /usr/bin/ditto "$HOME/../new/Example.app" "$6/Example.app"
      #|    printf %s "$6" > "$HOME/attached" ;;
      #|  detach)
      #|    test "$2" = "$(cat "$HOME/attached")"
      #|    mv "$2/Example.app" "$HOME/detached.app"
      #|    touch "$HOME/detached" ;;
      #|  *) exit 1 ;;
      #|esac
      #|exit 0
    ),
  )
  assert_true(@fs.can_execute("\{self.root}/replies/hdiutil"))
  ["app", "install", file, "--device", "spare", "--dry-run"]
}

///|
async test "an image is detached even when the unpacking process is killed" {
  with_bench(async fn(bench) {
    let args = bench.image_on_bench()
    bench.on_call(
      "plutil",
      0,
      (
        #|case "$*" in
        #|  */mounted/Example.app/Contents/Info.plist)
        #|    test "$PPID" -gt 1
        #|    /bin/ps -ww -o command= -p "$PPID" | grep -Fq -- "-- unpack $HOME/package.dmg"
        #|    kill -KILL "$PPID"
        #|    touch "$HOME/interrupted"
        #|    exit 1 ;;
        #|esac
        #|exec /usr/bin/plutil "$@"
      ),
    )
    bench.refused(args) |> ignore
    assert_true(@fs.exists("\{bench.root}/home/interrupted"))
    assert_true(@fs.exists("\{bench.root}/home/detached"))
  })
}

///|
async test "the disk image stays attached until the package has been copied" {
  with_bench(async fn(bench) {
    let args = bench.image_on_bench()
    assert_true(bench.did(args) is { "would": { "changed": True, .. }, .. })
    assert_true(@fs.exists("\{bench.root}/home/detached"))
    assert_eq(bench.version(), "1.0")
  })
}

///|
async test "only an attached image is detached on a bad package" {
  with_bench(async fn(bench) {
    let args = bench.image_on_bench()
    bench.sh("touch home/unreadable") |> ignore
    let (code, reply) = bench.tell(args)
    assert_true(code != 0 && reply.stringify().contains("bad image"))
    assert_eq(bench.sh("cat calls-hdiutil"), ".")
    bench.sh("mv home/unreadable home/saved") |> ignore
    bench.on_call("plutil", 1, "exit 1")
    assert_eq(bench.refused(args).0, "bad_package")
    assert_true(@fs.exists("\{bench.root}/home/detached"))
  })
}
