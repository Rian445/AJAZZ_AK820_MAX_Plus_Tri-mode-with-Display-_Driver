class Ak820Control < Formula
  desc "Native macOS app for the AJAZZ AK820 MAX keyboard"
  homepage "https://github.com/Rian445/AJAZZ_AK820_MAX_Plus_Tri-mode-with-Display-_Driver"
  url "https://github.com/Rian445/AJAZZ_AK820_MAX_Plus_Tri-mode-with-Display-_Driver.git", branch: "main"
  # Raise this after pushing app changes, or `brew upgrade` will not see them.
  version "1.0.0"

  depends_on macos: :sonoma

  def install
    # Homebrew already sandboxes the build, and SwiftPM cannot nest its own sandbox inside it.
    ENV["SWIFT_FLAGS"] = "--disable-sandbox"
    system "./build.sh"
    prefix.install "build/AK820 Control.app"
  end

  def caveats
    <<~EOS
      Copy the app into Applications (run this again after each upgrade):
        ditto "#{opt_prefix}/AK820 Control.app" "/Applications/AK820 Control.app"

      Then open it:
        open -a "AK820 Control"

      The app needs macOS 14.2 or later.
    EOS
  end

  test do
    system "/usr/bin/codesign", "--verify", "--strict", prefix/"AK820 Control.app"
  end
end
