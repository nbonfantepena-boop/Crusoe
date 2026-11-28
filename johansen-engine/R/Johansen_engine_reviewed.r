
johansen_test_custom <- function(data, lag = 1, model_type = 3, alpha = 0.05) {

  # ------------------------------------------------------------
  # 1. Input validation
  # ------------------------------------------------------------

  if (!is.matrix(data) && !is.data.frame(data)) {
    stop("'data' must be a matrix or data.frame.")
  }

  data <- as.matrix(data)
  storage.mode(data) <- "double"

  if (length(dim(data)) != 2 || ncol(data) < 2) {
    stop("'data' must contain at least two endogenous variables.")
  }

  if (any(!is.finite(data))) {
    stop("'data' cannot contain missing or non-finite values.")
  }

  if (length(lag) != 1 || !is.numeric(lag) ||
      is.na(lag) || lag < 1 || lag != as.integer(lag)) {
    stop("'lag' must be a positive integer.")
  }

  if (length(model_type) != 1 || !model_type %in% 1:5) {
    stop("'model_type' must be an integer between 1 and 5.")
  }

  if (length(alpha) != 1 || !is.numeric(alpha) ||
      is.na(alpha) || alpha <= 0 || alpha >= 1) {
    stop("'alpha' must be a number between 0 and 1.")
  }

  lag <- as.integer(lag)
  model_type <- as.integer(model_type)

  n_obs <- nrow(data)
  n_vars <- ncol(data)

  if (n_obs <= lag + n_vars + 1) {
    stop("Insufficient observations for the selected lag order and system dimension.")
  }

  var_names <- colnames(data)

  if (is.null(var_names)) {
    var_names <- paste0("Y", seq_len(n_vars))
  }

  # ------------------------------------------------------------
  # 2. Construct the VECM matrices
  # ------------------------------------------------------------

  diff_data <- diff(data)

  # Dependent variables: ΔY_t
  Y <- diff_data[lag:(n_obs - 1), , drop = FALSE]

  # Lagged endogenous levels: Y_(t-1)
  Z <- data[lag:(n_obs - 1), , drop = FALSE]

  T_eff <- nrow(Y)

  # Lagged first differences:
  # ΔY_(t-1), ..., ΔY_(t-p+1)
  X <- matrix(numeric(0), nrow = T_eff, ncol = 0)

  if (lag > 1) {
    for (i in seq_len(lag - 1)) {

      start_idx <- lag - i
      end_idx <- n_obs - 1 - i

      X_i <- diff_data[start_idx:end_idx, , drop = FALSE]

      X <- cbind(X, X_i)
    }
  }

  # ------------------------------------------------------------
  # 3. Deterministic specifications
  # ------------------------------------------------------------

  constant <- matrix(1, nrow = T_eff, ncol = 1)
  trend <- matrix(seq_len(T_eff), nrow = T_eff, ncol = 1)

  colnames(constant) <- "constant"
  colnames(trend) <- "trend"

  # Model I: No deterministic components
  #
  # Model II: Restricted constant
  #
  # Model III: Unrestricted constant
  #
  # Model IV: Unrestricted constant + restricted trend
  #
  # Model V: Unrestricted constant + unrestricted trend

  if (model_type == 2) {
    Z <- cbind(Z, constant)
  }

  if (model_type == 3) {
    X <- cbind(X, constant)
  }

  if (model_type == 4) {
    X <- cbind(X, constant)
    Z <- cbind(Z, trend)
  }

  if (model_type == 5) {
    X <- cbind(X, constant, trend)
  }

  # ------------------------------------------------------------
  # 4. Residualization
  # ------------------------------------------------------------

  residualize <- function(A, controls) {

    if (ncol(controls) == 0) {
      return(A)
    }

    qr_controls <- qr(controls)

    fitted_values <- qr.fitted(qr_controls, A)

    return(A - fitted_values)
  }

  # Residualized first differences
  R0 <- residualize(Y, X)

  # Residualized lagged levels
  R1 <- residualize(Z, X)

  # ------------------------------------------------------------
  # 5. Residual covariance matrices
  # ------------------------------------------------------------

  S00 <- crossprod(R0) / T_eff
  S11 <- crossprod(R1) / T_eff
  S01 <- crossprod(R0, R1) / T_eff
  S10 <- t(S01)

  # Numerical symmetrization
  S00 <- (S00 + t(S00)) / 2
  S11 <- (S11 + t(S11)) / 2

  # ------------------------------------------------------------
  # 6. Generalized eigenvalue problem
  # ------------------------------------------------------------

  # M = S01 * S11^(-1) * S10
  #
  # Solve:
  # M v = lambda * S00 * v

  S11_inv_S10 <- tryCatch(
    solve(S11, S10),
    error = function(e) {
      stop("S11 is singular. Check the data, lag order and deterministic specification.")
    }
  )

  M <- S01 %*% S11_inv_S10
  M <- (M + t(M)) / 2

  # Cholesky transformation:
  # S00 = U' U
  #
  # The transformed problem is symmetric.

  U <- tryCatch(
    chol(S00),
    error = function(e) {
      stop("S00 is not positive definite. Check the data and model specification.")
    }
  )

  U_inv <- backsolve(U, diag(n_vars))

  transformed_matrix <- t(U_inv) %*% M %*% U_inv
  transformed_matrix <- (transformed_matrix + t(transformed_matrix)) / 2

  eigen_result <- eigen(transformed_matrix, symmetric = TRUE)

  # Sort eigenvalues in descending order
  ordering <- order(eigen_result$values, decreasing = TRUE)

  eigen_values <- eigen_result$values[ordering]
  eigen_vectors <- eigen_result$vectors[, ordering, drop = FALSE]

  # Recover generalized eigenvectors
  eigen_vectors <- U_inv %*% eigen_vectors

  # Restrict eigenvalues to their admissible numerical range
  eigen_values <- pmax(0, pmin(eigen_values, 1 - .Machine$double.eps))

  # ------------------------------------------------------------
  # 7. Cointegrating vectors and adjustment coefficients
  # ------------------------------------------------------------

  # beta = S11^(-1) * S10 * eigenvectors

  beta <- S11_inv_S10 %*% eigen_vectors

  # Normalize each cointegrating vector by its first
  # endogenous-variable coefficient, when possible.

  for (j in seq_len(ncol(beta))) {

    if (abs(beta[1, j]) > .Machine$double.eps) {
      beta[, j] <- beta[, j] / beta[1, j]
    }
  }

  # Adjustment coefficients:
  #
  # alpha = S01 * beta * (beta' * S11 * beta)^(-1)

  beta_cov <- t(beta) %*% S11 %*% beta

  alpha_matrix <- tryCatch(
    t(solve(beta_cov, t(S01 %*% beta))),
    error = function(e) {
      stop("Unable to recover adjustment coefficients.")
    }
  )

  # ------------------------------------------------------------
  # 8. Trace and Maximum Eigenvalue statistics
  # ------------------------------------------------------------

  # Trace statistic:
  # -T * sum(log(1 - lambda_i)), for i = r+1, ..., k

  log_terms <- log1p(-eigen_values)

  trace_stat <- -T_eff * rev(cumsum(rev(log_terms)))

  # Maximum eigenvalue statistic:
  # -T * log(1 - lambda_(r+1))

  max_stat <- -T_eff * log_terms

  # ------------------------------------------------------------
  # 9. Critical values
  # ------------------------------------------------------------

  # Osterwald-Lenum (1992), 5% critical values,
  # unrestricted constant specification (Model III).

  trace_critical_values <- list(
    "2" = c(15.49, 3.84),
    "3" = c(29.80, 15.49, 3.84),
    "4" = c(47.85, 29.80, 15.49, 3.84)
  )

  max_critical_values <- list(
    "2" = c(14.26, 3.84),
    "3" = c(21.13, 14.26, 3.84),
    "4" = c(27.58, 21.13, 14.26, 3.84)
  )

  supported_inference <- (
    model_type == 3 &&
    alpha == 0.05 &&
    as.character(n_vars) %in% names(trace_critical_values)
  )

  if (supported_inference) {

    trace_crit <- trace_critical_values[[as.character(n_vars)]]
    max_crit <- max_critical_values[[as.character(n_vars)]]

    trace_reject <- trace_stat > trace_crit
    max_reject <- max_stat > max_crit

  } else {

    warning(
      paste(
        "Critical values are currently implemented only for",
        "Model III, alpha = 0.05, and systems with 2 to 4 variables.",
        "Test statistics will be returned, but inference is unavailable."
      )
    )

    trace_crit <- rep(NA_real_, n_vars)
    max_crit <- rep(NA_real_, n_vars)

    trace_reject <- rep(NA, n_vars)
    max_reject <- rep(NA, n_vars)
  }

  # ------------------------------------------------------------
  # 10. Results table
  # ------------------------------------------------------------

  results <- data.frame(
    rank = 0:(n_vars - 1),
    eigenvalue = eigen_values,
    trace_stat = trace_stat,
    trace_critical = trace_crit,
    trace_reject = trace_reject,
    max_stat = max_stat,
    max_critical = max_crit,
    max_reject = max_reject
  )

  # ------------------------------------------------------------
  # 11. Return results
  # ------------------------------------------------------------

  return(list(
    results = results,
    eigenvalues = eigen_values,
    beta = beta,
    alpha = alpha_matrix,
    S00 = S00,
    S11 = S11,
    S01 = S01,
    S10 = S10,
    residuals = list(
      R0 = R0,
      R1 = R1
    ),
    specification = list(
      model_type = model_type,
      lag = lag,
      alpha = alpha,
      n_variables = n_vars,
      observations = n_obs,
      effective_sample = T_eff,
      variable_names = var_names
    )
  ))
}
