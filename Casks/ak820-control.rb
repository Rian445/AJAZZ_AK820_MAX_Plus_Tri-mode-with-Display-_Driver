cask "ak820-control" do
  version "1.0.0"
  sha256 "c6d3fe215930807ec3874877961ea19ff2ada1b42ee084589b1fc0ae271f2e12"

  url "https://github.com/Rian445/AJAZZ_AK820_MAX_Plus_Tri-mode-with-Display-_Driver/releases/download/v#{version}/AK820-Control.zip"
  name "AK820 Control"
  desc "Settings app for the AJAZZ AK820 MAX keyboard"
  homepage "https://github.com/Rian445/AJAZZ_AK820_MAX_Plus_Tri-mode-with-Display-_Driver"

  depends_on macos: :sonoma

  app "AK820 Control.app"

  # The app is not notarized, so clear the download flag that makes Gatekeeper block it.
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/AK820 Control.app"]
  end

  zap trash: "~/Library/Containers/local.peripherals.ak820control"
end
