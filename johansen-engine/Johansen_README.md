# Johansen-Juselius Cointegration Engine

A ground-up implementation of the Johansen multivariate cointegration testing framework, based on Johansen (1988, 1991).

The project reconstructs the maximum-likelihood estimation procedure underlying multivariate cointegration analysis, emphasizing matrix-based estimation, deterministic specification, and statistical inference.

## 1. Econometric Foundation

The engine implements the Vector Error Correction Model (VECM) representation of a $\text{VAR}(p)$:

$$\Delta Y_t = \Pi Y_{t-1}+ \sum_{i=1}^{p-1}\Gamma_i\Delta Y_{t-i} +\varepsilon_t$$

where:

$$\Pi=\alpha\beta'$$

The rank of $\Pi$ determines the number of linearly independent cointegrating relationships.

The estimation procedure follows Johansen's reduced-rank regression approach, involving:

* **VECM Construction:** Builds the differenced dependent-variable matrix, lagged-level matrix, and lagged first-difference regressors from the original multivariate time series.
* **Conditional Residualization:** Removes the effects of short-run dynamics and unrestricted deterministic components from the differenced variables and lagged levels.
* **Covariance Estimation:** Constructs the residual covariance matrices required for the reduced-rank regression procedure.
* **Canonical Correlation Analysis:** Solves the generalized eigenvalue problem to identify the linear combinations that maximize the relationship between differenced variables and lagged levels.
* **Parameter Recovery:** Estimates the cointegrating vectors ($\beta$) and adjustment coefficients ($\alpha$).
* **Likelihood-Ratio Testing:** Calculates the Trace and Maximum Eigenvalue statistics to evaluate alternative cointegration rank hypotheses.

The underlying eigenvalue problem is:

$$\left\vert{}\lambda S_{11}-S_{10}S_{00}^{-1}S_{01}\right\vert{}=0$$

## 2. Deterministic Specifications

The implementation accommodates the five conventional Johansen deterministic cases.

| Model | Specification | Deterministic components |
| :--- | :--- | :--- |
| **I** | No deterministics | None |
| **II** | Restricted constant | Constant inside cointegration relation |
| **III** | Unrestricted constant | Constant outside cointegration relation |
| **IV** | Restricted trend | Constant outside; linear trend inside |
| **V** | Unrestricted trend | Constant and linear trend outside |

* **Restricted Deterministic Components:** Enter the cointegrating space and therefore affect the long-run equilibrium relationships. These components are incorporated into the lagged-level representation.
* **Unrestricted Deterministic Components:** Enter the differenced VAR independently of the cointegrating relationships, allowing deterministic effects to influence short-run dynamics.
* **Econometric Implications:** The placement of deterministic components affects both the estimated cointegrating relationships and the asymptotic distributions of the rank-test statistics. Consequently, the appropriate critical values depend on the selected deterministic specification.

## 3. Statistical Tests

**Trace Statistic**

$$-T\sum_{i=r+1}^{k}\ln(1-\hat{\lambda}_i)$$

* **Null Hypothesis:** The cointegration rank is less than or equal to $r$.
* **Alternative Hypothesis:** The cointegration rank is greater than $r$.
* **Interpretation:** Evaluates whether the system contains additional cointegrating relationships beyond the hypothesized rank.

**Maximum Eigenvalue Statistic**

$$-T\ln(1-\hat{\lambda}_{r+1})$$

* **Null Hypothesis:** The cointegration rank is exactly $r$.
* **Alternative Hypothesis:** The cointegration rank is $r+1$.
* **Interpretation:** Tests for the presence of one additional cointegrating relationship.

Both statistics are constructed from the ordered canonical eigenvalues, with the sample size $T$ corresponding to the effective estimation sample.

## 4. Implementation Status

* **Implemented Econometric Procedures:** VAR-to-VECM matrix construction, lagged endogenous levels, lagged first differences, deterministic specification, reduced-rank regression, generalized eigenvalue decomposition, Trace and Maximum Eigenvalue statistics, and recovery of cointegrating vectors and adjustment coefficients.
* **Available Statistical Inference:** Osterwald-Lenum (1992) 5% asymptotic critical values for Model III, covering systems containing two to four endogenous variables.
* **Critical-Value Development:** Complete critical-value tables for all five deterministic cases, additional significance levels (1%, 10%), and MacKinnon-Haug-Michelis (1999) response-surface approximations.
* **Rank Selection:** Automated cointegration rank selection and systematic comparison of Trace and Maximum Eigenvalue test outcomes.
* **Numerical Validation:** Benchmarking against established econometric implementations to assess numerical stability and consistency of the estimated eigenvalues, test statistics, and cointegrating relationships.
* **Cross-Language Validation:** Comparison of the Python and legacy R implementations under identical sample, lag, and deterministic specifications.

## 5. Usage

```python
import pandas as pd
from johansen_engine import JohansenCointegrationTest

data = pd.read_csv("example_data.csv")
variables = data[["GDP", "Consumption", "Investment"]]

model = JohansenCointegrationTest(
    data=variables,
    lags=2,
    model_type=3
)

results = model.fit(alpha=0.05)
print(results)
