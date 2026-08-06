import React, { useEffect, useRef, useState } from "react";
import { Mail, Lock, LogIn } from "lucide-react";
import { FormField } from "@/components/auth/FormField";
import { PasswordToggle } from "@/components/auth/PasswordToggle";
import { SubmitButton } from "@/components/auth/SubmitButton";
import { ServerError } from "@/components/auth/ServerError";

export interface SignInFormLabels {
  emailLabel: string;
  emailPlaceholder: string;
  passwordLabel: string;
  passwordPlaceholder: string;
  passwordToggleShow: string;
  passwordToggleHide: string;
  errorEmailRequired: string;
  errorEmailInvalid: string;
  errorPasswordRequired: string;
  submitLabel: string;
  pendingLabel: string;
}

interface Props {
  serverError?: string | null;
  labels: SignInFormLabels;
}

export default function SignInForm({ serverError, labels }: Props) {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [errors, setErrors] = useState<{ email?: string; password?: string }>({});
  const emailRef = useRef<HTMLInputElement>(null);
  const passwordRef = useRef<HTMLInputElement>(null);

  useEffect(() => {
    // Race: these are controlled inputs seeded from useState(""), so anything typed before
    // hydration finishes lives only in the DOM. Hydration's first re-render would otherwise
    // stomp it with the still-empty state. Adopt the DOM value once, right after mount.
    const emailEl = emailRef.current;
    if (emailEl) setEmail((prev) => (emailEl.value !== prev ? emailEl.value : prev));
    const passwordEl = passwordRef.current;
    if (passwordEl) setPassword((prev) => (passwordEl.value !== prev ? passwordEl.value : prev));
  }, []);

  function validate() {
    const next: typeof errors = {};
    if (!email.trim()) {
      next.email = labels.errorEmailRequired;
    } else if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      next.email = labels.errorEmailInvalid;
    }
    if (!password) {
      next.password = labels.errorPasswordRequired;
    }
    setErrors(next);
    return Object.keys(next).length === 0;
  }

  function clearError(field: keyof typeof errors) {
    if (errors[field]) setErrors((prev) => ({ ...prev, [field]: undefined }));
  }

  function handleSubmit(e: React.SubmitEvent<HTMLFormElement>) {
    if (!validate()) {
      e.preventDefault();
    }
  }

  return (
    <form method="POST" action="/api/auth/signin" className="space-y-4" onSubmit={handleSubmit} noValidate>
      <FormField
        id="email"
        type="email"
        label={labels.emailLabel}
        value={email}
        inputRef={emailRef}
        onChange={(v) => {
          setEmail(v);
          clearError("email");
        }}
        placeholder={labels.emailPlaceholder}
        error={errors.email}
        icon={<Mail className="size-4" />}
      />

      <FormField
        id="password"
        label={labels.passwordLabel}
        type={showPassword ? "text" : "password"}
        value={password}
        inputRef={passwordRef}
        onChange={(v) => {
          setPassword(v);
          clearError("password");
        }}
        placeholder={labels.passwordPlaceholder}
        error={errors.password}
        icon={<Lock className="size-4" />}
        endContent={
          <PasswordToggle
            visible={showPassword}
            onToggle={() => {
              setShowPassword(!showPassword);
            }}
            showLabel={labels.passwordToggleShow}
            hideLabel={labels.passwordToggleHide}
          />
        }
      />

      <ServerError message={serverError} />

      <SubmitButton pendingText={labels.pendingLabel} icon={<LogIn className="size-4" />}>
        {labels.submitLabel}
      </SubmitButton>
    </form>
  );
}
