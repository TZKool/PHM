package com.geostamp.watermark.geo

import com.geostamp.watermark.model.GeoPlace
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.OkHttpClient
import okhttp3.Request
import java.net.URLEncoder

/** 服务元信息：配额与坐标系写在这里，设置页直接展示，避免用户踩坑。 */
data class ProviderInfo(
    val id: String,
    val name: String,
    val coordSys: String,
    val quota: String,
    val note: String,
    val appliesAbroad: Boolean = false,
    /** OSM 免 Key，其余四家必须配置；未配置时直接提示，而不是静默换源。 */
    val requiresKey: Boolean = true,
)

object Providers {
    const val AMAP = "amap"
    const val TENCENT = "tencent"
    const val BAIDU = "baidu"
    const val TIANDITU = "tianditu"
    const val OSM = "osm"

    val ALL = listOf(
        ProviderInfo(AMAP, "高德地图", "GCJ-02", "个人 5000 次/日 · QPS 3", "POI/门牌最全，城市精度优先"),
        ProviderInfo(TENCENT, "腾讯位置服务", "GCJ-02", "个人 6000 次/日 · QPS 5", "地址语义好，周边 POI 丰富"),
        ProviderInfo(BAIDU, "百度地图", "BD-09", "个人 300 次/日 · QPS 3", "可直接传 WGS84，适合低配额兜底"),
        ProviderInfo(TIANDITU, "天地图", "CGCS2000", "约 7000 次/日（以控制台为准）", "官方测绘底图，境外不可用"),
        ProviderInfo(OSM, "OpenStreetMap", "WGS84", "公共实例 1 次/秒", "免 Key，全球可用，国内精度一般", appliesAbroad = true, requiresKey = false),
    )

    fun info(id: String): ProviderInfo? = ALL.firstOrNull { it.id == id }
}

/** 统一的逆地理接口；实现类自行完成坐标系换算与 JSON 解析。 */
interface ReverseGeocoder {
    val info: ProviderInfo
    suspend fun reverse(lat: Double, lng: Double, key: String): GeoPlace
}

private val json = Json { ignoreUnknownKeys = true; isLenient = true }

private fun JsonObject.str(vararg path: String): String? {
    var cur: JsonObject = this
    for (i in path.indices) {
        val key = path[i]
        if (i == path.lastIndex) {
            return cur[key]?.jsonPrimitive?.contentOrNull?.takeIf { it.isNotBlank() }
        }
        cur = cur[key]?.jsonObject ?: return null
    }
    return null
}

private fun JsonObject.obj(key: String): JsonObject? = this[key]?.jsonObject
private fun JsonObject.arr(key: String): JsonArray? = this[key]?.jsonArray
private fun JsonObject.num(key: String): Int? = this[key]?.jsonPrimitive?.intOrNull

open class HttpGeocoder(
    override val info: ProviderInfo,
    private val client: OkHttpClient,
) : ReverseGeocoder {

    protected suspend fun get(url: String, headers: Map<String, String> = emptyMap()): String = withContext(Dispatchers.IO) {
        val builder = Request.Builder().url(url).get()
        headers.forEach { (k, v) -> builder.header(k, v) }
        client.newCall(builder.build()).execute().use { response ->
            if (!response.isSuccessful) error("HTTP ${response.code}")
            response.body?.string().orEmpty()
        }
    }

    override suspend fun reverse(lat: Double, lng: Double, key: String): GeoPlace = error("not implemented")

    protected fun fail(message: String): Nothing = throw IllegalStateException(message)
}

/** 高德：WGS84 -> GCJ-02，extensions=all 取 POI/AOI，最近 POI 用于描述到楼栋。 */
class AmapGeocoder(client: OkHttpClient) : HttpGeocoder(Providers.ALL[0], client) {
    override suspend fun reverse(lat: Double, lng: Double, key: String): GeoPlace {
        if (key.isBlank()) fail("未配置高德 Key")
        val (gLat, gLng) = Coordinate.wgs84ToGcj02(lat, lng)
        val url = "https://restapi.amap.com/v3/geocode/regeo?key=$key&location=$gLng,$gLat" +
            "&extensions=all&radius=1000&roadlevel=0&output=JSON"
        val root = json.parseToJsonElement(get(url)).jsonObject
        if (root.str("status") != "1") fail(root.str("info") ?: "高德返回异常")
        val regeocode = root.obj("regeocode") ?: fail("高德结果为空")
        val comp = regeocode.obj("addressComponent")
        val pois = regeocode.arr("pois") ?: JsonArray(emptyList())
        val nearest = pois.mapNotNull { it as? JsonObject }
            .mapNotNull { p ->
                val name = p.str("name") ?: return@mapNotNull null
                val distance = p.str("distance")?.toIntOrNull()
                name to distance
            }
            .minByOrNull { it.second ?: Int.MAX_VALUE }
        val aoi = (regeocode.arr("aois") ?: JsonArray(emptyList())).firstOrNull() as? JsonObject
        val number = comp?.str("streetNumber", "number")
        val street = comp?.str("street") ?: comp?.str("streetNumber", "street")
        val township = comp?.str("township")
        val poiName = nearest?.first ?: aoi?.str("name")
        val poiDistance = nearest?.second

        val address = regeocode.str("formatted_address") ?: ""
        val level = when {
            !number.isNullOrBlank() -> "门牌号"
            !poiName.isNullOrBlank() -> "兴趣点"
            !street.isNullOrBlank() -> "街道"
            !township.isNullOrBlank() -> "乡镇"
            else -> "区县"
        }
        return GeoPlace(
            providerId = info.id, providerName = info.name,
            address = address, poi = poiName,
            province = comp?.str("province"), city = comp?.str("city")?.ifBlank { null },
            district = comp?.str("district"), township = township,
            street = street, number = number,
            level = level, distance = poiDistance,
            coordSys = info.coordSys,
        )
    }
}

/** 腾讯：location 顺序是 lat,lng；get_poi=1 返回周边地点。 */
class TencentGeocoder(client: OkHttpClient) : HttpGeocoder(Providers.ALL[1], client) {
    override suspend fun reverse(lat: Double, lng: Double, key: String): GeoPlace {
        if (key.isBlank()) fail("未配置腾讯 Key")
        val (gLat, gLng) = Coordinate.wgs84ToGcj02(lat, lng)
        val url = "https://apis.map.qq.com/ws/geocoder/v1/?location=$gLat,$gLng&key=$key&get_poi=1&poi_options=radius=1000;page_size=5"
        val root = json.parseToJsonElement(get(url)).jsonObject
        if (root.num("status") != 0) fail(root.str("message") ?: "腾讯返回异常")
        val result = root.obj("result") ?: fail("腾讯结果为空")
        val comp = result.obj("address_component")
        val ad = result.obj("ad_info")
        val pois = result.arr("pois") ?: JsonArray(emptyList())
        val firstPoi = pois.firstOrNull() as? JsonObject
        val recommend = result.obj("formatted_addresses")?.str("recommend")
        val address = recommend ?: result.str("address") ?: ""
        val number = comp?.str("street_number")
        val street = comp?.str("street")
        val poiName = firstPoi?.str("title")
        val poiDistance = firstPoi?.num("_distance")
        val level = when {
            !number.isNullOrBlank() -> "门牌号"
            !poiName.isNullOrBlank() -> "兴趣点"
            !street.isNullOrBlank() -> "街道"
            else -> "区县"
        }
        return GeoPlace(
            providerId = info.id, providerName = info.name,
            address = address, poi = poiName,
            province = ad?.str("province") ?: comp?.str("province"),
            city = ad?.str("city") ?: comp?.str("city"),
            district = ad?.str("district") ?: comp?.str("district"),
            township = comp?.str("town") ?: comp?.str("township"),
            street = street, number = number,
            level = level, distance = poiDistance,
            coordSys = info.coordSys,
        )
    }
}

/** 百度：直接 coordtype=wgs84ll，省去二次换算误差。 */
class BaiduGeocoder(client: OkHttpClient) : HttpGeocoder(Providers.ALL[2], client) {
    override suspend fun reverse(lat: Double, lng: Double, key: String): GeoPlace {
        if (key.isBlank()) fail("未配置百度 AK")
        val url = "https://api.map.baidu.com/reverse_geocoding/v3/?ak=$key&output=json&coordtype=wgs84ll" +
            "&location=$lat,$lng&extensions_poi=1&radius=1000&ret_coordtype=bd09ll"
        val root = json.parseToJsonElement(get(url)).jsonObject
        if (root.num("status") != 0) fail(root.str("message") ?: "百度返回异常")
        val result = root.obj("result") ?: fail("百度结果为空")
        val comp = result.obj("addressComponent")
        val poi = result.arr("pois")?.firstOrNull() as? JsonObject
        val number = comp?.str("street_number")
        val street = comp?.str("street")
        val poiName = poi?.str("name")
        val poiDistance = poi?.num("distance")
        val level = when {
            !number.isNullOrBlank() -> "门牌号"
            !poiName.isNullOrBlank() -> "兴趣点"
            !street.isNullOrBlank() -> "街道"
            else -> "区县"
        }
        return GeoPlace(
            providerId = info.id, providerName = info.name,
            address = result.str("formatted_address"), poi = poiName,
            province = comp?.str("province"), city = comp?.str("city"),
            district = comp?.str("district"), township = comp?.str("town"),
            street = street, number = number,
            level = level, distance = poiDistance,
            coordSys = info.coordSys,
        )
    }
}

/** 天地图：CGCS2000 与 WGS84 厘米级差异，可直接传 EXIF 坐标。 */
class TiandituGeocoder(client: OkHttpClient) : HttpGeocoder(Providers.ALL[3], client) {
    override suspend fun reverse(lat: Double, lng: Double, key: String): GeoPlace {
        if (key.isBlank()) fail("未配置天地图 TK")
        val post = """{"lon":$lng,"lat":$lat,"ver":1}"""
        val url = "https://api.tianditu.gov.cn/geocoder?postStr=${URLEncoder.encode(post, "UTF-8")}&type=geocode&tk=$key"
        val root = json.parseToJsonElement(get(url)).jsonObject
        if (root.str("status") != "0") fail(root.str("msg") ?: "天地图返回异常")
        val result = root.obj("result") ?: fail("天地图结果为空")
        result.str("formatted_address") ?: fail("天地图无地址")
        val comp = result.obj("addressComponent")
        val number = comp?.str("street_number") ?: comp?.str("number")
        val street = comp?.str("street")
        val levelRaw = result.str("level") ?: ""
        val level = when {
            levelRaw.contains("门牌") || !number.isNullOrBlank() -> "门牌号"
            levelRaw.contains("兴趣点") || levelRaw.contains("POI") -> "兴趣点"
            !street.isNullOrBlank() -> "街道"
            else -> levelRaw.ifBlank { "区县" }
        }
        return GeoPlace(
            providerId = info.id, providerName = info.name,
            address = result.str("formatted_address"),
            poi = result.str("keyWord"),
            province = comp?.str("province"), city = comp?.str("city"),
            district = comp?.str("county"), township = comp?.str("town"),
            street = street, number = number,
            level = level, coordSys = info.coordSys,
        )
    }
}

/** OSM Nominatim：境外兜底；必须带 User-Agent，遵守 1 req/s。 */
class OsmGeocoder(client: OkHttpClient) : HttpGeocoder(Providers.ALL[4], client) {
    override suspend fun reverse(lat: Double, lng: Double, key: String): GeoPlace {
        val url = "https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=$lat&lon=$lng" +
            "&accept-language=zh-CN&addressdetails=1&zoom=18"
        val root = json.parseToJsonElement(
            get(url, mapOf("User-Agent" to "GeoStamp/1.0 (photo watermark app)"))
        ).jsonObject
        val address = root.str("display_name") ?: fail("OSM 无结果")
        val comp = root.obj("address")
        val road = comp?.str("road")
        val house = comp?.str("house_number")
        val poi = comp?.str("amenity") ?: comp?.str("building") ?: comp?.str("tourism")
        val level = when {
            !house.isNullOrBlank() -> "门牌号"
            !poi.isNullOrBlank() -> "兴趣点"
            !road.isNullOrBlank() -> "街道"
            else -> "区县"
        }
        return GeoPlace(
            providerId = info.id, providerName = info.name,
            address = address, poi = poi,
            province = comp?.str("state"), city = comp?.str("city") ?: comp?.str("town"),
            district = comp?.str("suburb") ?: comp?.str("county"),
            township = comp?.str("village"), street = road, number = house,
            level = level, coordSys = info.coordSys,
        )
    }
}

fun buildGeocoder(id: String, client: OkHttpClient): ReverseGeocoder? = when (id) {
    Providers.AMAP -> AmapGeocoder(client)
    Providers.TENCENT -> TencentGeocoder(client)
    Providers.BAIDU -> BaiduGeocoder(client)
    Providers.TIANDITU -> TiandituGeocoder(client)
    Providers.OSM -> OsmGeocoder(client)
    else -> null
}