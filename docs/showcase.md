# Showcase

Every screenshot here is rendered from the repo's own data with [vhs](https://github.com/charmbracelet/vhs). Regenerate them all from the repo root:

```sh
docs/showcase/make-screenshots.sh
```

## judge.png

`docs/showcase/judge.tape`: looks up Judge Sabraw by name, then prints the first rule of the judge's civil procedures with its verbatim quote.

```sh
tools/standing-orders judge sabraw | head -11
sed -n 29,42p courts/ninth-circuit/california/federal/southern-district/judges/2821-dana-makoto-sabraw/orders/civil-procedures/order.org
```

![judge.png](showcase/judge.png)
