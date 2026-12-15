# Password recovery

In the Supabase project, open Authentication → Email Templates → Reset Password.
Replace the default reset link with this HTML and save the template.

```html
<h2>Reset your UniSphere password</h2>
<p>Enter this code in UniSphere to choose a new password.</p>
<p><strong>{{ .Token }}</strong></p>
<p>Never share this code. If you didn't request a reset, ignore this email.</p>
```

Test with a registered account. Choose Forgot password? on the sign-in screen,
request a code, enter it with a new password twice, and sign in with the new password.
