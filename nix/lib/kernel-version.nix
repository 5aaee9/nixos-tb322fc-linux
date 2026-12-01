{ lib, src }:
let
  lines = lib.splitString "\n" (builtins.readFile (src + "/Makefile"));
  field =
    name:
    let
      matches = lib.concatMap (
        line:
        let
          m = builtins.match "${name}[ \t]*=[ \t]*([^ \t\r#]*).*" line;
        in
        if m == null then [ ] else [ (builtins.head m) ]
      ) lines;
    in
    if matches == [ ] then
      throw "Could not parse ${name} from ${toString src}/Makefile"
    else
      builtins.head matches;
  major = field "VERSION";
  minor = field "PATCHLEVEL";
  patch = field "SUBLEVEL";
  extra = field "EXTRAVERSION";
  base = if patch == "" then "${major}.${minor}" else "${major}.${minor}.${patch}";
in
assert lib.assertMsg (
  major != "" && minor != ""
) "Malformed kernel version in ${toString src}/Makefile";
{
  inherit
    major
    minor
    patch
    extra
    ;
  majorMinor = "${major}.${minor}";
  version = "${base}${extra}";
}
