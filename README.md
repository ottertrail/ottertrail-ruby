# ottertrail

The Ruby SDK for [Ottertrail](https://ottertrail.dev), web analytics and error tracking.

It has three parts, for your server and your scripts:

- `Ottertrail.sign_user_id` signs the ID of a signed-in user, so that Ottertrail can trust that the ID came from you.
- `Ottertrail.track` sends events of signed-in users from your server, such as a payment or a cancelled subscription.
- `Ottertrail::Client` reads and changes your instance's data through its API, with an API key.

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
6. Once your site sends a signature with every user ID, open General in the project's settings. Under Signed user IDs, turn on "Require signed user IDs". Events with a missing or wrong signature are still stored, without the user ID.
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

After your site sends signatures, turn on "Require signed user IDs" in the project's settings. Events with a missing or wrong signature are still stored, without the user ID.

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

## Send events from your server

Some events happen on your server, not in the browser: a payment, a renewed subscription, a cancelled order. `Ottertrail.track` sends them to Ottertrail with the project's secret key.

```ruby
require "ottertrail"

# Reads OTTERTRAIL_HOST and OTTERTRAIL_SECRET_KEY.
result = Ottertrail.track(
  {name: "subscription_started", user_id: user.id, properties: {plan: "team"}}
)
result.stored # => 1
```

Set two variables where your server runs:

```sh
export OTTERTRAIL_HOST=https://your-instance.ottertrail.app
export OTTERTRAIL_SECRET_KEY=sk_...
```

`OTTERTRAIL_HOST` is the address where your instance's dashboard opens. The secret key is in the project's settings: on the General tab, under Keys, press Show.

The events show in Users and on each user's page, in Retention, and in Custom events. They do not show in Web analytics, Funnels, or Experiments, because those count visits, and an event from your server has no visit.

### `Ottertrail.track(events, host: nil, secret_key: nil, environment: nil, release: nil, timeout: 10)`

It sends the events in one request, waits for the answer, and returns an `Ottertrail::Result` with three counts:

- `stored`: the events that were stored. An event that was sent before, with the same ID, counts here too.
- `too_old`: the events more than 24 hours old. They are not stored.
- `ignored`: the events that your plan does not store, for example above its monthly limit.

`events` is one event, or an Array of 1 to 50. Each event is a Hash with Symbol keys:

| Key            | Required | Value                                                                                                                                                                                                                            |
| -------------- | -------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `:name`        | Yes      | 1 to 200 characters, without control characters. The tracker's names are refused: `pageview`, `engagement`, `experiment`, `error`, `outbound_link`, `file_download`, `not_found`, and `vitals`.                                 |
| `:user_id`     | Yes      | A `String`, or an `Integer` from -(2\*\*53 - 1) to 2\*\*53 - 1. It is trimmed as `Ottertrail.sign_user_id` trims it, and has 1 to 200 characters after that, on one line. Use the same ID as the tracker, so the events join that user. |
| `:properties`  | No       | A flat Hash of at most 30 entries. Each name is a `String` or a `Symbol` of 1 to 100 characters. Each value is a `String` of at most 500 characters, an `Integer`, a finite `Float`, `true`, `false`, or `nil`. At most 8 KB as JSON. |
| `:path`        | No       | The page that the event is about, such as `/checkout`. It starts with one `/`, and has at most 2,048 characters. The instance drops a query or a fragment.                                                                      |
| `:occurred_at` | No       | When it happened: a `Time`, or an `Integer` of milliseconds since 1970. The default is now.                                                                                                                                      |
| `:id`          | No       | A UUID. The default is a new random UUID. Send the same ID again, and the instance stores the event once.                                                                                                                       |

The options:

- `host`: the instance's address, such as `https://your-instance.ottertrail.app`. The default is `ENV["OTTERTRAIL_HOST"]`. It must start with `https://`. Only `localhost`, `127.0.0.1`, and `[::1]` can use `http://`.
- `secret_key`: the project's secret key. The default is `ENV["OTTERTRAIL_SECRET_KEY"]`.
- `environment`: such as `staging`. 1 to 64 letters, digits, dots, underscores, or hyphens, starting with a letter or a digit. Leave it out for production.
- `release`: the release of your server, such as `api@2.3.0`. 1 to 200 characters, without spaces.
- `timeout`: the seconds that each try waits to connect, to send, and for the answer. The default is 10.

```ruby
Ottertrail.track(
  [
    {name: "invoice_paid", user_id: 42, properties: {amount: 49.0, currency: "EUR"}},
    {name: "seats_changed", user_id: 42, properties: {seats: 12}, occurred_at: Time.now - 60}
  ],
  environment: "staging",
  release: "api@2.3.0"
)
```

### Retries

A request can fail on the way, or the instance can be busy. Then `Ottertrail.track` tries again, up to 3 tries in all. It retries after a network error or a timeout, and after the answers 429 and 503. It waits as long as the instance's `Retry-After` header says, at most 30 seconds. Without the header, it waits 1 second, then 2. Every try sends the same events with the same IDs, so the instance stores each one once.

`Ottertrail.track` blocks while it waits. To keep a web request fast, call it from a background job.

### Errors

Before it sends anything, `Ottertrail.track` checks every argument. When one is wrong, it raises a `TypeError` for a wrong type, or an `ArgumentError` for a wrong value, and sends nothing. Each message starts with `Ottertrail: ` and says what is wrong.

When the instance refuses the events, or when the last try fails, it raises an `Ottertrail::Error`:

- `status`: the HTTP status, such as `401`. It is `nil` when no answer came.
- `code`: the instance's error code, such as `unknown_key`, or `nil`.
- `message`: the status, the code, and the instance's message.

```ruby
begin
  Ottertrail.track({name: "invoice_paid", user_id: 42})
rescue Ottertrail::Error => error
  logger.warn("Ottertrail: #{error.status} #{error.code}")
end
```

The codes:

| Status | Code          | Why                                                                                  |
| ------ | ------------- | ------------------------------------------------------------------------------------ |
| 400    | `bad_request` | The request does not have the form that the instance expects.                       |
| 400    | `bad_event`   | An event is not valid, for example its `occurred_at` is more than 5 minutes ahead.   |
| 401    | `unknown_key` | No project has this secret key. It may have been replaced in the project's settings. |
| 403    | `refused`     | The instance cannot save events now.                                                 |
| 413    |               | The request is larger than 64 KB. Send fewer events at a time.                       |
| 429    | `too_many`    | Too many events. Retried first.                                                      |
| 503    | `unavailable` | The instance could not save the events. Retried first.                               |

No error message contains the secret key.

## Read and change data with the API

`Ottertrail::Client` calls your instance's API, version 1, with a person's API key. Each route of the API is one method.

1. In Ottertrail, open the account's menu at the bottom of the rail, then **API keys**. Press **Create key**.
2. Choose **Read only** or **Read and write**, then create the key and copy it. Ottertrail shows the key only once.
3. Set two variables where your script or server runs:

   ```sh
   export OTTERTRAIL_HOST=https://your-instance.ottertrail.app
   export OTTERTRAIL_API_KEY=otk_...
   ```

4. List the projects, then read Web analytics of one project for the last 30 days:

   ```ruby
   require "ottertrail"

   # Reads OTTERTRAIL_HOST and OTTERTRAIL_API_KEY.
   client = Ottertrail::Client.new

   project = client.list_projects["projects"].first
   report = client.web_analytics(project["id"], period: "30d", country: ["MY", "SG"])
   report["current"]["visitors"] # => 1234
   ```

The [API reference](https://ottertrail.dev/docs/api) has a page for each route, with its parameters and an example answer.

### `Ottertrail::Client.new(host: nil, api_key: nil, timeout: 10)`

- `host`: the instance's address, such as `https://your-instance.ottertrail.app`. The default is `ENV["OTTERTRAIL_HOST"]`. It follows the rules of `Ottertrail.track`.
- `api_key`: your API key, `otk_` followed by 64 lower-case hex characters. The default is `ENV["OTTERTRAIL_API_KEY"]`.
- `timeout`: the seconds that each try waits to connect, to send, and for the answer. The default is 10.

The client checks all three when you create it, before it sends a request. `inspect` shows the address and the timeout, but never the key. You can use one client in many threads, because each try opens its own connection.

### Methods

Each method has the name of its operation in the API's OpenAPI file, such as `list_projects`, `web_analytics`, or `update_check`. The comment of each method links to its page in the reference.

- Path parameters come first, in the order of the path, as in `client.trace(project_id, trace_id)`.
- A GET takes its query parameters in an optional Hash. Use the names of the reference, such as `period`, `entryPage`, or `"country.not"`. An Array sends the parameter once for each value. The client leaves out a parameter whose value is `nil`.
- A POST, a PUT, or a PATCH takes its JSON body in a Hash. The body is required.
- Each method returns the instance's answer as a Hash with String keys.

```ruby
client.web_analytics(project_id, period: "7d", "page.contains": "/blog", "country.not": "US")
client.create_goal(project_id, name: "Pricing", step: {type: "page", path: "/pricing"})
```

A method that changes data needs a key with **Read and write**. Its comment says so. A key never deletes data: delete data in the dashboard.

A later version of the API can add fields to an answer. The client returns them in the Hash, and your code can ignore them.

### Retries

The client tries a request up to 3 times in all.

- It retries a GET, a PUT, or a PATCH after a network error, a timeout, or the answers 429, 502, 503, and 504.
- It retries a POST only after 429, because the instance refuses it before it does any work.

It waits as long as the instance's `Retry-After` header says, at most 30 seconds. Without the header, it waits 1 second, then 2. A method blocks while it waits.

### Errors

When an argument is wrong, a method raises a `TypeError` or an `ArgumentError` before it sends the request.

When the instance refuses a request, the method raises an `Ottertrail::APIError`:

- `status`: the HTTP status, such as `403`.
- `code`: the instance's error code, such as `read_only`, or `nil`.
- `api_message`: the instance's message, which says what to correct, or `nil`.
- `message`: the status, the code, and the instance's message.

[API keys](https://ottertrail.dev/docs/instance/api-keys#answers-that-refuse-a-request) lists the codes. An `Ottertrail::APIError` also comes when the answer is not a JSON object.

The client does not follow a redirect, so that the key goes only to the host that you chose. An instance on a domain of its own answers its `ottertrail.app` address with a 307. The error's message then names the new address. Use that address as the host.

When a request cannot reach the instance after every try, the method raises an `Ottertrail::NetworkError`. Its `status` and `code` are `nil`. When the answer does not come within the timeout, the error is an `Ottertrail::TimeoutError`, which is a kind of `Ottertrail::NetworkError`.

Each of these errors is an `Ottertrail::Error`. Their messages never contain the API key.

```ruby
begin
  client.list_projects
rescue Ottertrail::APIError => error
  logger.warn("Ottertrail: #{error.status} #{error.code}")
rescue Ottertrail::NetworkError => error
  logger.warn(error.message)
end
```

### Limits

- Each answer is a plain Hash. Typed models of the answers are planned for a later version.
- All of a person's keys together make 100 requests an hour on Hobby, and 300 on other plans. Above that, the instance answers 429.
- A Read and write key makes at most 30 changes an hour. All API keys of the instance together make at most 100 changes an hour. A change is a POST, PUT, or PATCH request. Above the limit, the instance answers 429 `too_many_requests`.
- The client sends one request at a time for each call. Its methods block until the answer comes.

## Ruby versions

Ruby 3.3 and later. Each version is tested on Ruby 3.3, 3.4, and 4.0.

## License

[MIT](LICENSE)
