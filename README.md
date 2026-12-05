# ottertrail

The Ruby SDK for [Ottertrail](https://ottertrail.dev), web analytics and error tracking.

Version 0.1 has one method, `Ottertrail.sign_user_id`. It signs the ID of a signed-in user on your server, so that Ottertrail can trust that the ID came from you.

## Install

```sh
bundle add ottertrail
```

Or `gem install ottertrail`. It has no dependencies and includes RBS type signatures.

## Quick start

Ottertrail's tracker can attach a signed-in user's ID to events. Anyone with the project's public key can send any user ID. This SDK signs IDs on your server, so Ottertrail can check them.

1. In Ottertrail, open the project's settings. On the General tab, under Keys, press Show beside the secret key, and copy it.
2. Set `OTTERTRAIL_SECRET_KEY` in your server's environment. Replace `sk_...` with the key you copied, then start or restart your app. Keep the key out of browser code and out of source control:

   ```sh
   export OTTERTRAIL_SECRET_KEY=sk_...
   ```

3. On your server, sign the signed-in user's ID when you render their page or return their sign-in details:

   ```ruby
   require "ottertrail"

   # Reads the key from OTTERTRAIL_SECRET_KEY.
   signature = Ottertrail.sign_user_id(user.id)
   ```

4. Update the tracker snippet from the General tab in your page template. Replace `USER_ID` with the signed-in user's ID, and `SIGNATURE` with the signature from step 3. Use your template's HTML escaping for the ID. Leave out both attributes for visitors who are not signed in:

   ```html
   <script defer src="https://your-instance.ottertrail.app/t.js" data-key="pk_..."
     data-user-id="USER_ID" data-user-signature="SIGNATURE"></script>
   ```

   In a single-page app, return the user ID and its signature from your server. Once the tracker has loaded, call `window.ottertrail?.identify(userId, signature)` after sign-in, and when a page load restores a signed-in session. Call `window.ottertrail?.reset()` at sign-out.

5. Open your site and sign in. The user shows on the project's Users page.
6. Once your site sends a signature with every user ID, open General in the project's settings. Under Signed user IDs, turn on "Only accept signed user IDs". Events with a missing or wrong signature are still stored, without the user ID.
7. To check it, sign in as a user who has not used the site before. The user shows on the Users page only when the signature is correct.

## `Ottertrail.sign_user_id(user_id, secret_key = nil)`

```ruby
require "ottertrail"

Ottertrail.sign_user_id(current_user.id) # => "f9ce1dc6..."
```

Returns the signature of `user_id` as 64 lower-case hex characters: the HMAC-SHA256 of the trimmed ID, keyed with the project's secret key.

- `user_id`: a `String`, or an `Integer` from -(2\*\*53 - 1) to 2\*\*53 - 1, which is signed as its decimal text. It is trimmed with the rules of JavaScript's `trim()`, as the tracker trims it. These differ from Ruby's `strip`. A string in another encoding is converted to UTF-8 first.
- `secret_key`: the project's secret key, `sk_` followed by 64 lower-case hex characters, from the project's settings. If you leave it out, the method reads `ENV["OTTERTRAIL_SECRET_KEY"]`.

Put the signature in the page beside the ID: in `data-user-signature` on the tracker's script tag, or as the second argument of `ottertrail.identify(id, signature)`.

After your site sends signatures, turn on "Only accept signed user IDs" in the project's settings. Events with a missing or wrong signature are still stored, without the user ID.

### Example with Sinatra

```ruby
require "sinatra"
require "ottertrail"

get "/" do
  # Your own sign-in sets current_user.
  identity = ""
  if current_user
    id = Rack::Utils.escape_html(current_user.id.to_s)
    signature = Ottertrail.sign_user_id(current_user.id)
    identity = %( data-user-id="#{id}" data-user-signature="#{signature}")
  end

  <<~HTML
    <!doctype html>
    <html>
      <head>
        <script defer src="https://your-instance.ottertrail.app/t.js" data-key="pk_..."#{identity}></script>
      </head>
      <body>Hello</body>
    </html>
  HTML
end
```

Run it with the key in the environment:

```sh
OTTERTRAIL_SECRET_KEY=sk_... ruby app.rb
```

### Example with Rails

Add a helper, and put `<%= ottertrail_tag %>` in the `<head>` of your layout:

```ruby
module ApplicationHelper
  def ottertrail_tag
    data = {key: "pk_..."}
    if current_user
      data[:user_id] = current_user.id
      data[:user_signature] = Ottertrail.sign_user_id(current_user.id)
    end
    tag.script(defer: true, src: "https://your-instance.ottertrail.app/t.js", data:)
  end
end
```

Set `OTTERTRAIL_SECRET_KEY` where your app runs, or pass the key from your credentials: `Ottertrail.sign_user_id(current_user.id, Rails.application.credentials.ottertrail_secret_key)`.

### Keep the secret key on the server

Anyone who has the secret key can send events with any user ID. Use it only in server code. Never put it in a page, in JavaScript that runs in a browser, or in a public repository. The public key (`pk_...`) is the one that goes in the page.

### Errors

`Ottertrail.sign_user_id` raises a `TypeError` when:

- the user ID is not a `String` or an `Integer`: `true`, `false`, and floats such as `42.0` are refused,
- the secret key is not a `String`.

It raises an `ArgumentError` when:

- an `Integer` ID is outside -(2\*\*53 - 1) to 2\*\*53 - 1, the integers that JavaScript holds exactly,
- the ID is not valid UTF-8, or cannot be converted to UTF-8, such as a binary string with bytes that are not ASCII (call `force_encoding(Encoding::UTF_8)` on a binary string that holds UTF-8),
- the trimmed ID is empty or longer than 200 characters, counted as JavaScript counts them: a character above U+FFFF, such as an emoji, counts 2,
- the ID has a control character, such as a line break,
- there is no secret key, or it is not `sk_` followed by 64 lower-case hex characters.

The error message never contains the secret key.

## Ruby versions

Ruby 3.3 and later. Each version is tested on Ruby 3.3, 3.4, and 4.0.

## License

[MIT](LICENSE)
