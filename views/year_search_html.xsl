<xsl:stylesheet xmlns:xsl="http://www.w3.org/1999/XSL/Transform" version="3.0">

	<xsl:param name="home-web-gui" required="yes"/>
	<xsl:param name="home-web-api" required="yes"/>
	<xsl:param name="tenant" required="yes"/>
	<xsl:param name="year" required="yes"/>

	<xsl:template match="/">
		<page>
			<body>
				<ul class="nav">
					<li>
						<a href="{$home-web-gui}/{$tenant}/{$year}/index.html">Jahresübersicht</a>
					</li>
				</ul>

				<h3>Jahressuche <xsl:value-of select="$year"/></h3>
				<form method="get" action="{$home-web-gui}/{$tenant}/{$year}/search.html" style="margin-bottom:1.5rem;">
					<input type="search" name="q" value="{/result/Search/@q}" placeholder="Über alles suchen…" style="min-width:18rem; padding:0.4rem;"/>
					<input type="hidden" name="scope" value="all"/>
					<button type="submit">Suchen</button>
				</form>

				<xsl:apply-templates select="result/Search"/>
			</body>
		</page>
	</xsl:template>

	<xsl:template match="Search">
		<p>
			<xsl:choose>
				<xsl:when test="Hint">
					<xsl:value-of select="Hint"/>
				</xsl:when>
				<xsl:when test="@count = '0' or not(Hit)">
					Keine Treffer für „<xsl:value-of select="@q"/>“.
				</xsl:when>
				<xsl:otherwise>
					<xsl:value-of select="@count"/> Treffer
					<span style="color:#666;"> (Scope: <xsl:value-of select="@scope"/>)</span>
				</xsl:otherwise>
			</xsl:choose>
		</p>
		<table>
			<thead>
				<tr>
					<th>Art</th>
					<th>Ort</th>
					<th>Treffer</th>
					<th>Ausschnitt</th>
				</tr>
			</thead>
			<tbody>
				<xsl:apply-templates select="Hit"/>
			</tbody>
		</table>
	</xsl:template>

	<xsl:template match="Hit[@kind='process']">
		<tr>
			<td>Vorgang</td>
			<td>
				<a href="{$home-web-gui}/{$tenant}/{$year}/binders/{@binder}/index.html">
					<xsl:value-of select="@binder"/>
				</a>
			</td>
			<td>
				<a href="{$home-web-gui}/{$tenant}/{$year}/binders/{@binder}/{@id}/search.html">
					<xsl:value-of select="(@name, @id)[1]"/>
				</a>
				<xsl:if test="@date != ''">
					<span style="color:#666;"> · <xsl:value-of select="@date"/></span>
				</xsl:if>
			</td>
			<td><xsl:value-of select="@snippet"/></td>
		</tr>
	</xsl:template>

	<xsl:template match="Hit[@kind='transfer']">
		<tr>
			<td>Transfer</td>
			<td>
				<a href="{$home-web-gui}/{$tenant}/{$year}/transfer/index.html">Transfer</a>
			</td>
			<td>
				<a href="{$home-web-gui}/{$tenant}/{$year}/transfer/{encode-for-uri(@name)}">
					<xsl:value-of select="@name"/>
				</a>
			</td>
			<td><xsl:value-of select="@snippet"/></td>
		</tr>
	</xsl:template>

	<xsl:template match="Hit[@kind='banking']">
		<tr>
			<td>Bank</td>
			<td>
				<a href="{$home-web-gui}/{$tenant}/{$year}/banking/{@kto}/index.html">
					Konto <xsl:value-of select="@kto"/>
				</a>
			</td>
			<td>
				<a href="{$home-web-gui}/{$tenant}/{$year}/banking/{@kto}/index.html">
					<xsl:value-of select="@id"/>
				</a>
				<xsl:if test="@date != ''">
					<span style="color:#666;"> · <xsl:value-of select="@date"/></span>
				</xsl:if>
				<xsl:if test="@amount != ''">
					<span style="color:#666;"> · <xsl:value-of select="@amount"/></span>
				</xsl:if>
			</td>
			<td><xsl:value-of select="@snippet"/></td>
		</tr>
	</xsl:template>

	<xsl:template match="Hit[@kind='mail']">
		<tr>
			<td>E-Mail</td>
			<td>
				<a href="{$home-web-gui}/{$tenant}/{$year}/mail/index.html">
					<xsl:value-of select="(@folder, 'INBOX')[1]"/>
				</a>
			</td>
			<td>
				<a href="{$home-web-gui}/{$tenant}/{$year}/mail/{@id}/index.html">
					<xsl:value-of select="(@subject, @id)[1]"/>
				</a>
				<xsl:if test="@from != ''">
					<span style="color:#666;"> · <xsl:value-of select="@from"/></span>
				</xsl:if>
			</td>
			<td><xsl:value-of select="@snippet"/></td>
		</tr>
	</xsl:template>

	<xsl:template match="Hit">
		<tr>
			<td><xsl:value-of select="@kind"/></td>
			<td/>
			<td><xsl:value-of select="(@name, @id)[1]"/></td>
			<td><xsl:value-of select="@snippet"/></td>
		</tr>
	</xsl:template>

</xsl:stylesheet>
