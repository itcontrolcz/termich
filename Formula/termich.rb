class Termich < Formula
  desc "Native macOS terminal with searchable sessions and linked panes"
  homepage "https://github.com/itcontrolcz/termich"
  url "https://github.com/itcontrolcz/termich/archive/refs/tags/v0.13.0.tar.gz"
  version "0.13.0"
  sha256 "9236f24c60179c466d495c8c62763f56948350ba6d26d302afc9554bae60576a"
  license "MIT"
  revision 1

  depends_on arch: :arm64
  depends_on macos: :ventura

  def install
    ENV["TERMICH_HOMEBREW_PREFIX"] = HOMEBREW_PREFIX.to_s
    ENV["TERMICH_OUTPUT_DIR"] = (buildpath/"dist").to_s
    system "./build.command", "--homebrew"
    prefix.install "dist/Termich.app"
    (bin/"termich").write <<~EOS
      #!/bin/sh
      exec /usr/bin/open -n "#{opt_prefix}/Termich.app" --args "$@"
    EOS
    chmod 0755, bin/"termich"
  end

  # Homebrew can rewrite Mach-O linkage after install; restore the bundle seals.
  if respond_to?(:post_install_steps)
    post_install_steps do
      run "/usr/bin/codesign", args: ["--force", "--sign", "-",
                                      "{{prefix}}/Termich.app/Contents/Frameworks/Sparkle.framework"]
      run "/usr/bin/codesign", args: ["--force", "--sign", "-", "{{prefix}}/Termich.app"]
      run "/usr/bin/codesign", args: ["--verify", "--deep", "--strict", "{{prefix}}/Termich.app"]
    end
  else
    define_method(:post_install) do
      app = prefix/"Termich.app"
      system "/usr/bin/codesign", "--force", "--sign", "-", app/"Contents/Frameworks/Sparkle.framework"
      system "/usr/bin/codesign", "--force", "--sign", "-", app
      system "/usr/bin/codesign", "--verify", "--deep", "--strict", app
    end
  end

  def caveats
    <<~EOS
      Start Termich with:
        termich
      Or open:
        #{opt_prefix}/Termich.app

      You can add an alias to this app in Applications or the Dock.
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
