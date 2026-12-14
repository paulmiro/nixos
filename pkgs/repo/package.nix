{
  git,
  lib,
  openssh,
  writers,
  ...
}:
writers.writeRubyBin "repo" { } ''
  ENV["PATH"] = "#{ENV["PATH"]}:${
    lib.makeBinPath [
      git
      openssh
    ]
  }"
  ${builtins.readFile ./repo.rb}
''
