# valid

Validates Baf structs with rules written as attributes on the struct or its fields.

```baf
import (
	"errors"
	"fmt"
	"valid"
)

@valid.custom(s => {
	if s.password != s.confirm {
		return valid.at("confirm", "must match password")
	}
	return nil
})
type Signup struct {
	@valid.text(.req, .min(3), .max(32), .regexp("^[a-z0-9_]+$"))
	pub username str

	@valid.int(.req, .min(18))
	pub age *i64

	pub password str
	pub confirm  str
}

fn main() void {
	err := valid.check_all(&Signup{username: "Al", password: "x"})
	all, ok := errors.as<*valid.Errors>(err)
	if ok {
		for _, i := range all.issues {
			fmt.printf("%s: %s\n", i.path, i.message)
		}
	}
}
```

```
username: must be at least 3 characters
username: must match ^[a-z0-9_]+$
age: is required
confirm: must match password
```

[example/main.baf](example/main.baf) is a longer example.

If the compiler reports `undefined package 'valid'`, write the import as `valid "valid"`, with this project's
name in quotes. Some versions of Baf name a project's root package after the folder it is in.

## Checking

| Function | Runs | Returns |
|---|---|---|
| `valid.check(&v)` | rules up to the first failure | `*valid.Issue` as an `error`, or `nil` |
| `valid.check_all(&v)` | every rule | `*valid.Errors` as an `error`, or `nil` |

An `Issue` has a `path` such as `items[0].sku`, a `code` such as `min`, and a `message`. Paths use the
names from `@json.Field`. Get at them with `errors.as`, as above.

Fields are checked in declared order, each with everything nested in it, and then the struct's own rules.
Structs inside pointers, slices, arrays and maps are validated too. A field that lacks a required value
reports only `is required`, so write `.req` in its first attribute.

## Rules

| Attribute | Works on | Rules |
|---|---|---|
| `@valid.text(...)` | `str`, `*str` | `.req`, `.min(n)`, `.max(n)`, `.max_bytes(n)`, `.email`, `.in({...})`, `.regexp("...")`, `.custom(f)` |
| `@valid.int(...)` | integers and pointers to them | `.req` (pointers only), `.min(n)`, `.max(n)`, `.in({...})`, `.custom(f)` |
| `@valid.list(...)` | slices, maps | `.req`, `.min(n)`, `.max(n)`, `.custom(f)` |
| `@valid.custom(f)` | any field, or a struct | a function that returns an `error` |

A use that makes no sense, such as `text` on an integer, `min` above `max` or an invalid regular
expression, is a compile error.

### Missing values

`.req` rejects `nil`, an empty string and an empty list. Without it, `nil` passes, but an empty string is
still checked, so `""` fails `.min(3)`. Use `*str` for text that may be left out.

An integer cannot be required unless it is a pointer, because decoding JSON leaves a missing one at 0.

### Characters and bytes

`.min` and `.max` on `text` count Unicode code points. `len` counts bytes, and so does `.max_bytes`.
Neither always matches what people see as one character:

| Text | `len`, `.max_bytes` | `.min`, `.max` | People see |
|---|---|---|---|
| `hello` | 5 | 5 | 5 |
| `héllo` | 6 | 5 | 5 |
| `日本語` | 9 | 3 | 3 |
| `👍🏽` | 8 | 2 | 1 |
| `👨‍👩‍👧` | 18 | 5 | 1 |

Use `.min` and `.max` for limits that people see, and `.max_bytes` for limits of a database or protocol.

### Allowed values

`.in` takes a list. To share one between fields, return it from a function:

```baf
fn colors() []str {
	return []str{"red", "blue"}
}

type Shirt struct {
	@valid.text(.in(colors()))
	pub color str
	@valid.int(.in({38, 40, 42}))
	pub size i64
}
```

Baf enums cannot take a variable number of values, so `.in("red", "blue")` and `.in(...colors())` do not compile.

### Patterns

`.regexp("...")` takes a regular expression, fails with the code `pattern`, and can be repeated.

A match anywhere is enough: `[a-z]+` accepts `123abc!!`. Write `^[a-z]+$` to match the whole text.

Backreferences such as `\1` can take exponential time on text chosen by an attacker. Other patterns take
time linear in the length of the text.

### Custom rules

Pass a function by name, or a lambda. To give a shared check a parameter, call it from a lambda:

```baf
@valid.text(.req, .custom(s => at_most(s, 4)))
pub code str
```

`.custom` can be repeated, and runs after the other rules of its attribute. In `text` it is skipped for text
that is not valid UTF-8. Use the attribute `@valid.custom(f)` for a struct or a field of any other type.

On a pointer field the function gets the pointer, and is not called for `nil`. On a struct, `valid.at`
places the failure on a field, and `errors.join` reports several at once.

## Limits

- Rules go on structs and their public fields. A rule on a private field or an enum is a compile error,
  reported inside this package with a type name that says why. Rules on type aliases are not supported.
- A field takes one attribute of each kind. `.regexp` and `.custom` can be repeated inside one.
- Values in private fields and enum payloads are not validated.
- Data nested more than 1000 structs deep is rejected. Pointers that form a cycle are fine, but a map that
  contains itself is not.

## Development

Needs a Baf compiler that can store functions in attributes.

```bash
baf test
tests/run_errors.sh   # programs that must not compile
```

Set `BAF` to use another compiler with `run_errors.sh`.
