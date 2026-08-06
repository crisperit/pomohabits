import React, { useEffect, useRef, useState } from "react";
import { Mail, Lock, UserPlus } from "lucide-react";
import { FormField } from "@/components/auth/FormField";
import { PasswordToggle } from "@/components/auth/PasswordToggle";
import { SubmitButton } from "@/components/auth/SubmitButton";
import { ServerError } from "@/components/auth/ServerError";

const MIN_PASSWORD_LENGTH = 6;

export interface SignUpFormLabels {
  emailLabel: string;
  emailPlaceholder: string;
  passwordLabel: string;
  passwordPlaceholder: string;
  confirmPasswordLabel: string;
  confirmPasswordPlaceholder: string;
  passwordToggleShow: string;
  passwordToggleHide: string;
  passwordHint: string;
  errorEmailRequired: string;
  errorEmailInvalid: string;
  errorPasswordRequired: string;
  errorPasswordTooShort: string;
  errorConfirmPasswordRequired: string;
  errorPasswordMismatch: string;
  submitLabel: string;
  pendingLabel: string;
}

interface Props {
  serverError?: string | null;
  labels: SignUpFormLabels;
}

export default function SignUpForm({ serverError, labels }: Props) {
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [confirmPassword, setConfirmPassword] = useState("");
  const [showPassword, setShowPassword] = useState(false);
  const [showConfirmPassword, setShowConfirmPassword] = useState(false);
  const [errors, setErrors] = useState<{ email?: string; password?: string; confirmPassword?: string }>({});
  const emailRef = useRef<HTMLInputElement>(null);
  const passwordRef = useRef<HTMLInputElement>(null);
  const confirmPasswordRef = useRef<HTMLInputElement>(null);

  useEffect(() => {
    // Race: these are controlled inputs seeded from useState(""), so anything typed before
    // hydration finishes lives only in the DOM. Hydration's first re-render would otherwise
    // stomp it with the still-empty state. Adopt the DOM value once, right after mount.
    const emailEl = emailRef.current;
    if (emailEl) setEmail((prev) => (emailEl.value !== prev ? emailEl.value : prev));
    const passwordEl = passwordRef.current;
    if (passwordEl) setPassword((prev) => (passwordEl.value !== prev ? passwordEl.value : prev));
    const confirmPasswordEl = confirmPasswordRef.current;
    if (confirmPasswordEl) {
      setConfirmPassword((prev) => (confirmPasswordEl.value !== prev ? confirmPasswordEl.value : prev));
    }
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
    } else if (password.length < MIN_PASSWORD_LENGTH) {
      next.password = labels.errorPasswordTooShort;
    }

    if (!confirmPassword) {
      next.confirmPassword = labels.errorConfirmPasswordRequired;
    } else if (password !== confirmPassword) {
      next.confirmPassword = labels.errorPasswordMismatch;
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

  const passwordHint =
    !errors.password && password.length > 0 && password.length < MIN_PASSWORD_LENGTH ? (
      <p className="text-muted-foreground mt-1 text-xs">{labels.passwordHint}</p>
    ) : undefined;

  return (
    <form method="POST" action="/api/auth/signup" className="space-y-4" onSubmit={handleSubmit} noValidate>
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
        hint={passwordHint}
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

      <FormField
        id="confirmPassword"
        name="confirmPassword"
        label={labels.confirmPasswordLabel}
        type={showConfirmPassword ? "text" : "password"}
        value={confirmPassword}
        inputRef={confirmPasswordRef}
        onChange={(v) => {
          setConfirmPassword(v);
          clearError("confirmPassword");
        }}
        placeholder={labels.confirmPasswordPlaceholder}
        error={errors.confirmPassword}
        icon={<Lock className="size-4" />}
        endContent={
          <PasswordToggle
            visible={showConfirmPassword}
            onToggle={() => {
              setShowConfirmPassword(!showConfirmPassword);
            }}
            showLabel={labels.passwordToggleShow}
            hideLabel={labels.passwordToggleHide}
          />
        }
      />

      <ServerError message={serverError} />

      <SubmitButton pendingText={labels.pendingLabel} icon={<UserPlus className="size-4" />}>
        {labels.submitLabel}
      </SubmitButton>
    </form>
  );
}
