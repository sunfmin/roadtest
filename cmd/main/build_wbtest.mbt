///|
async test "the first app installed in a run is held to its version, and another build of it needs a new run" {
  with_bench(async fn(bench) {
    bench.project_file(
      (
        #|{"kind":"roadtest.app","version":1,"name":"Example","platform":"mac","bundle_id":"com.example.app","installed":"~/Applications/Example.app","cases":[{"id":"newer","area":"main","situation":"Install the new one over the old","expected":"Everything is there"}]}
      ),
    )
    // The released one, and a new test build of the version under test.
    bench.sh(
      (
        #|mkdir old again
        #|cp -R home/Applications/Example.app old/; cp -R new/Example.app again/
        #|echo mended > again/Example.app/Contents/Resources/mended
        #|/usr/bin/codesign -f -s - again/Example.app
      ),
    )
    |> ignore
    let install = from => {
      [
        "app",
        "install",
        "\{bench.root}/\{from}/Example.app",
        "--device",
        "spare",
      ]
    }
    let start = [
      "run", "start", "--kind", "quick", "--version", "2.0", "--device", "spare",
    ]
    assert_eq(bench.refused(start).0, "other_build")
    bench.did(["app", "remove", "--device", "spare"]) |> ignore
    assert_true(bench.did(start) is { "run": { "build": Null, .. }, .. })
    let (code, fix) = bench.refused(install("old"))
    assert_eq(code, "other_build")
    assert_true(fix.contains("install the package of 2.0 first"), msg=fix)
    assert_eq(bench.version(), "none")
    bench.did(install("new")) |> ignore
    guard bench.did(["run", "show"])
      is {
        "run": {
          "build": {
            "version": String("2.0"),
            "build": String("7"),
            "signature": String(signature),
            ..
          },
          ..
        },
        ..
      } else {
      fail("the run is of no build")
    }
    // The hash in the code's signature, not a checksum of the files.
    assert_true(
      signature.contains(":") && !signature.has_prefix("sum:"),
      msg=signature,
    )
    let (code, fix) = bench.refused(install("again"))
    assert_eq(code, "other_build")
    assert_true(
      fix.contains("start a new run: what was passed was passed by other code"),
      msg=fix,
    )
    // An upgrade starts from the older version, and counts on the new one.
    let result = ["result", "newer", "--outcome", "passed"]
    bench.did(install("old")) |> ignore
    assert_true(bench.did(result) is { "uncounted": String(_), .. })
    bench.did(install("new")) |> ignore
    assert_true(bench.did(result) is { "uncounted": Null, .. })
    assert_true(
      bench.did(["run", "end"])
      is {
        "run": { "reasons": [{ "reason": String("only_quick"), .. }], .. },
        ..
      },
    )
  })
}
