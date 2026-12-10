class Termich < Formula
  desc "Native macOS terminal with searchable sessions and linked panes"
  homepage "https://github.com/itcontrolcz/termich"
  url "https://github.com/itcontrolcz/termich/archive/15f2d79aa222d216c958bf8801d849f5cf59645f.tar.gz"
  version "0.17.13"
  sha256 "de133c88a71e27290efaee2784d97a0378481c6665a3be653199ccffddfc0ed0"
  license "MIT"

  depends_on arch: :arm64
  depends_on macos: :ventura

  def install
    ENV["TERMICH_HOMEBREW_PREFIX"] = HOMEBREW_PREFIX.to_s
    ENV["TERMICH_OUTPUT_DIR"] = (buildpath/"dist").to_s
    system "./build.command", "--homebrew"
    prefix.install "dist/Termich.app"
    (bin/"termich").write <<~EOS
      #!/bin/sh
      exec /usr/bin/open "#{opt_prefix}/Termich.app" --args "$@"
    EOS
    chmod 0755, bin/"termich"
  end

  # Homebrew can rewrite Mach-O linkage after install; restore the bundle seals.
  if respond_to?(:post_install_steps)
    post_install_steps do
      run "/bin/sh", args: ["{{prefix}}/Termich.app/Contents/Resources/sign-homebrew.sh",
                            "{{prefix}}/Termich.app"]
      run "/bin/sh", args: ["{{prefix}}/Termich.app/Contents/Resources/link-homebrew.sh", "{{prefix}}/Termich.app"]
    end
  else
    define_method(:post_install) do
      app = prefix/"Termich.app"
      system "/bin/sh", app/"Contents/Resources/sign-homebrew.sh", app
      system "/bin/sh", app/"Contents/Resources/link-homebrew.sh", app
    end
  end

  def caveats
    <<~EOS
      Start Termich with:
        termich
      Or open:
        #{opt_prefix}/Termich.app

      Termich is linked into ~/Applications automatically. Drag it to the Dock if desired.
      Quit any older ZIP installation before opening the Homebrew version.
      Updates from the app run brew update, then brew upgrade for this formula.
      The app is built locally and is not Apple-notarized. Gatekeeper is not disabled.
      Building requires Swift 5.9+ from Xcode/Command Line Tools.
    EOS
  end

  test do
    system "/usr/bin/codesign", "--verify", "--deep", "--strict", prefix/"Termich.app"
    system "#{prefix}/Termich.app/Contents/MacOS/Termich", "--localization-check", "en", "-AppleLanguages", "(en)"
  end
end
