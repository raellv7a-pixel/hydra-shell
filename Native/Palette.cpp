#include <algorithm>
#include <cstddef>
#include <cstdint>
#include <vector>

extern "C" int hydra_wsmeans_v1(const double *points, const uint32_t *weights,
                                size_t n, double *centers,
                                uint32_t *populations, size_t k) noexcept {
  if (points == nullptr || weights == nullptr || centers == nullptr ||
      populations == nullptr) {
    return 1;
  }
  if (k < 1 || k > 128 || n < k || n > 12544) {
    return 1;
  }

  uint64_t total_weight = 0;
  for (size_t i = 0; i < n; ++i) {
    total_weight += weights[i];
    if (total_weight > 12544) {
      return 1;
    }
  }

  // Fixed-size scratch for the bounded cluster count.
  uint32_t pixel_count_sums[128];
  double component_l[128];
  double component_a[128];
  double component_b[128];

  try {
    std::vector<double> distance_rows(static_cast<size_t>(k) * k, 0.0);
    std::vector<uint32_t> cluster_indices(n);
    for (size_t i = 0; i < n; ++i) {
      cluster_indices[i] = static_cast<uint32_t>(i % k);
    }

    for (size_t iteration = 0; iteration < 10; ++iteration) {
      size_t points_moved = 0;

      // Inter-cluster distance matrix; each row sorted as it is built.
      // The diagonal entry is intentionally left with its previous sorted-row
      // value to match the Python reference exactly.
      for (size_t i = 0; i < k; ++i) {
        const double *ci = centers + i * 3;
        const double ci_l = ci[0];
        const double ci_a = ci[1];
        const double ci_b = ci[2];
        double *row_i = distance_rows.data() + i * k;
        for (size_t j = i + 1; j < k; ++j) {
          const double *cj = centers + j * 3;
          const double dL = ci_l - cj[0];
          const double da = ci_a - cj[1];
          const double db = ci_b - cj[2];
          const double dist = dL * dL + da * da + db * db;
          distance_rows[j * k + i] = dist;
          row_i[j] = dist;
        }
        std::sort(row_i, row_i + k);
      }

      // Assignment step: nearest cluster for each point.
      for (size_t i = 0; i < n; ++i) {
        const double *point = points + i * 3;
        const size_t prev_idx = cluster_indices[i];
        const double *prev_cluster = centers + prev_idx * 3;
        const double p_l = point[0];
        const double p_a = point[1];
        const double p_b = point[2];
        double dL = p_l - prev_cluster[0];
        double da = p_a - prev_cluster[1];
        double db = p_b - prev_cluster[2];
        const double prev_dist = dL * dL + da * da + db * db;

        double min_dist = prev_dist;
        int new_idx = -1;
        const double threshold = 4.0 * prev_dist;
        const double *row = distance_rows.data() + prev_idx * k;

        for (size_t j = 0; j < k; ++j) {
          if (row[j] >= threshold) {
            break;
          }
          const double *c = centers + j * 3;
          dL = p_l - c[0];
          da = p_a - c[1];
          db = p_b - c[2];
          const double dist = dL * dL + da * da + db * db;
          if (dist < min_dist) {
            min_dist = dist;
            new_idx = static_cast<int>(j);
          }
        }

        if (new_idx != -1) {
          ++points_moved;
          cluster_indices[i] = static_cast<uint32_t>(new_idx);
        }
      }

      // Early stop.
      if (points_moved == 0 && iteration > 0) {
        break;
      }

      // Update step: compute new centroids as weighted mean in Lab space.
      for (size_t i = 0; i < k; ++i) {
        pixel_count_sums[i] = 0;
        component_l[i] = 0.0;
        component_a[i] = 0.0;
        component_b[i] = 0.0;
      }

      for (size_t i = 0; i < n; ++i) {
        const size_t cidx = cluster_indices[i];
        const double *pt = points + i * 3;
        const uint32_t count = weights[i];
        pixel_count_sums[cidx] += count;
        const double w = static_cast<double>(count);
        component_l[cidx] += pt[0] * w;
        component_a[cidx] += pt[1] * w;
        component_b[cidx] += pt[2] * w;
      }

      for (size_t i = 0; i < k; ++i) {
        const uint32_t count = pixel_count_sums[i];
        double *ci = centers + i * 3;
        if (count == 0) {
          ci[0] = 0.0;
          ci[1] = 0.0;
          ci[2] = 0.0;
        } else {
          const double dcount = static_cast<double>(count);
          ci[0] = component_l[i] / dcount;
          ci[1] = component_a[i] / dcount;
          ci[2] = component_b[i] / dcount;
        }
      }
    }

    for (size_t i = 0; i < k; ++i) {
      populations[i] = pixel_count_sums[i];
    }
  } catch (...) {
    return 1;
  }

  return 0;
}
