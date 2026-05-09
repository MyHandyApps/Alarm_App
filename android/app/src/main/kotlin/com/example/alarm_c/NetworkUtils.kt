package com.example.alarm_c

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build

object NetworkUtils {
    fun isNetworkAvailable(context: Context): Boolean {
        val connectivityManager = context.getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            val network = connectivityManager.activeNetwork ?: return false
            val capabilities = connectivityManager.getNetworkCapabilities(network) ?: return false
            capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
                (capabilities.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                 capabilities.hasTransport(NetworkCapabilities.TRANSPORT_CELLULAR) ||
                 capabilities.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET) ||
                 capabilities.hasTransport(NetworkCapabilities.TRANSPORT_VPN) ||
                 capabilities.hasTransport(NetworkCapabilities.TRANSPORT_BLUETOOTH))
        } else {
            @Suppress("DEPRECATION")
            connectivityManager.activeNetworkInfo?.isConnected ?: false
        }
        // NOTE: Removed the google.com reachability ping that was here before.
        // Pinging google.com before every Binance API call caused ALL network requests
        // to silently fail on any network where google.com is blocked or slow
        // (corporate WiFi, restricted networks, certain regions).
        // The OS connectivity check above is sufficient — let the Binance call itself
        // handle actual reachability failures via its own try/catch.
    }
}
