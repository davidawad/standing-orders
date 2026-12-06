# Renders docs/showcase/judge.png. Run docs/showcase/make-screenshots.sh from the repo root.
Output docs/showcase/judge.gif
Set Shell bash
Set FontSize 15
Set Width 1400
Set Height 660
Set Padding 20
Set TypingSpeed 0ms
Hide
Type "export PS1='$ '" Enter
Type "clear" Enter
Sleep 500ms
Show
Type "tools/standing-orders judge sabraw | head -11" Enter
Sleep 4s
Type "sed -n 29,42p courts/ninth-circuit/california/federal/southern-district/judges/2821-dana-makoto-sabraw/orders/civil-procedures/order.org" Enter
Sleep 1s
Screenshot docs/showcase/judge.png
Sleep 1s
