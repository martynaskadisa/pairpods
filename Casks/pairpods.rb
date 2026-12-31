cask "pairpods" do
  version "0.1.0"
  sha256 "db92786b98b4ef89414525aca1b9477ba38e140de1bd056bd5277cec33c62ddc"

  url "https://github.com/martynaskadisa/pairpods/releases/download/v#{version}/PairPods.dmg",
      verified: "github.com/martynaskadisa/pairpods/"
  name "PairPods"
  desc "Share audio between two headphones"
  homepage "https://martynaskadisa.github.io/pairpods/"

  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "PairPods.app"

  uninstall quit: "com.martynaskadisa.pairpods"

  zap trash: [
    "~/Library/Preferences/com.martynaskadisa.pairpods.plist",
    "~/Library/Saved Application State/com.martynaskadisa.pairpods.savedState",
  ]
end
