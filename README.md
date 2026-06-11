
# Better Accent

Full disclosure: this project was mostly vibe-coded. It's a personal tool I built for Mac because I use a QWERTY keyboard but still need to type French accents easily (I hate macos solution).

The tool is inspired by the PowerToys Quick Accent feature, but with my own personal twist.

Configuration is easy to tweak. The current idea is to just run it locally, and I'll do a proper polish on the codebase when I have the time + a proper release !

## How to setup/use
```
defaults write -g ApplePressAndHoldEnabled -bool false
# reboot for apply the change
# In system settings, you will need to keep the "Key repeat rate" + "Delay until repeat" turned on if you want to cycle by holding space but it's not mandatory

swift build
swift rune
```
